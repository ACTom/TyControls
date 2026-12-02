#!/usr/bin/env python3
"""Refresh Lazarus previews after editing a Modern example's .tycss.

The .lpi's TYCSS resource names the source. The committed LFM previews let the
designer open a themed form without a build, an IDE extension, or a local path.
Run with --check to verify that the generated styles are current.
"""

import argparse
from pathlib import Path
import re
import xml.etree.ElementTree as ET


MODERN = Path(__file__).resolve().parent
CONTROLLER = re.compile(r"(?ms)^  object PreviewTheme: TTyStyleController\n(.*?)^  end\n")
GENERATED_PROPERTIES = re.compile(
    r"(?m)^    (?:Density|Mode|StyleOverride) =[^\n]*\n(?:^      [^\n]*\n)*"
)
PASCAL_STRING = re.compile(r"'(?:[^'\r\n]|'')*'")


def runtime_override(program):
    assignment = re.search(r"(?m)^\s*TyDefaultController\.StyleOverride := (.+);$", program)
    if assignment is None:
        return ""
    expression = assignment[1].strip()
    if expression.isidentifier():
        declaration = re.search(
            rf"(?m)^\s*{expression}\s*=\s*({PASCAL_STRING.pattern}"
            rf"(?:\s*\+\s*{PASCAL_STRING.pattern})*)\s*;",
            program,
        )
        if declaration is None:
            raise ValueError(f"Could not read {expression} for the preview")
        expression = declaration[1]
    if PASCAL_STRING.sub("", expression).replace("+", "").strip():
        raise ValueError("Expected a string for the runtime StyleOverride")
    return "".join(part[1:-1].replace("''", "'") for part in PASCAL_STRING.findall(expression))


def lfm_style(css):
    chunks = []
    for line in css.splitlines(keepends=True):
        for start in range(0, len(line), 100):
            fragment = line[start:start + 100].encode("utf-8")
            tokens = re.findall(rb"[\x20-\x7e]+|[^\x20-\x7e]", fragment)
            chunks.append("".join(
                "'" + token.decode("ascii").replace("'", "''") + "'"
                if 32 <= token[0] <= 126 else f"#{token[0]}"
                for token in tokens
            ))
    return "    StyleOverride =\n      " + " +\n      ".join(chunks) + "\n"


def sync_project(project, density, check):
    root = ET.parse(project)
    resource = next(entry for entry in root.findall("./ProjectOptions/General/Resources/*")
                    if entry.get("ResourceName") == "TYCSS")
    theme = project.parent / resource.attrib["FileName"]
    source = theme.read_text(encoding="utf-8").strip()
    program = next(project.parent.glob("*.lpr")).read_text(encoding="utf-8")
    mode = re.search(r"TyDefaultController\.Mode := '([^']+)';", program)
    mode = mode[1] if mode else "light"
    patch = runtime_override(program)

    # Application themes normally sit below the density layer. Repeat only
    # shared tokens redefined by the application so the LFM has the same order.
    keys = set(re.findall(r"(--[\w-]+)\s*:", source))
    shared = [value for key, value in density if key in keys]
    density_patch = ":root {\n" + "\n".join(f"  {value}" for value in shared) + "\n}\n" if shared else ""
    header = f"/* Generated from {theme.name} by sync_design_themes.py. */\n"
    preview = lfm_style(header + source + "\n" + density_patch + (patch + "\n" if patch else ""))
    # Ant Design uses its example CSS as a patch above the built-in theme.
    theme_override = lfm_style(header + source + "\n")

    stale = []
    for form in sorted(project.parent.glob("*.lfm")):
        original = form.read_bytes().decode("utf-8")
        lfm = original.replace("\r\n", "\n")
        match = CONTROLLER.search(lfm)
        if match is None:
            stale.append(form.relative_to(MODERN))
            continue
        properties = GENERATED_PROPERTIES.sub("", match[1])
        style = theme_override if "    ThemeName = " in properties else preview
        body = f"    Density = tdModern\n    Mode = '{mode}'\n" + style + properties
        updated = lfm[:match.start(1)] + body + lfm[match.end(1):]
        if updated != lfm:
            if check:
                stale.append(form.relative_to(MODERN))
            else:
                if "\r\n" in original:
                    updated = updated.replace("\n", "\r\n")
                form.write_bytes(updated.encode("utf-8"))
    return stale


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="report missing or stale previews")
    parser.add_argument("examples", nargs="*", metavar="EXAMPLE", help="example folders to refresh")
    args = parser.parse_args()
    projects = {path.parent.name: path for path in sorted(MODERN.glob("*/*.lpi"))}
    unknown = sorted(set(args.examples) - projects.keys())
    if unknown:
        parser.error(f"unknown example: {', '.join(unknown)}")

    pack = MODERN.parents[1] / "source" / "tyControls.DensityPack.pas"
    density = re.findall(r"' +((--[\w-]+): [^']+;)'", pack.read_text(encoding="utf-8"))
    density = [(key, value) for value, key in density]
    stale = []
    for name in args.examples or projects:
        stale.extend(sync_project(projects[name], density, args.check))
    if stale:
        for form in stale:
            print(f"Missing or stale design preview: {form}")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
