#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Move a form's controls out of its TTyFormSurface: the form file (.lfm) and its unit.

    python scripts/remove-form-surface.py [--dry-run] <files or directories>...
    python scripts/remove-form-surface.py --self-test

TyControls 4.0 deprecates TTyFormSurface (it goes in 5.0): a TTyForm holds its title bar and
controls itself. This does to form files in bulk what "Move controls out of the Surface" on the
form's context menu does in the IDE. Plain Python 3, no third-party modules.

WHAT IT CHANGES
---------------
For every .lfm given (directories are searched; directories named lib or backup are not):
  * `object <Name>: TTyFormSurface` directly under the form: its header line, its own property
    lines and its closing `end` are removed, and its controls move up one level (two spaces
    less indentation). Nothing else in the file changes.
  * In the unit beside it (same base name, .pas or .pp): the field line `<Name>: TTyFormSurface;`
    is removed, and so is `tyControls.FormSurface` in a uses clause when nothing else in the unit
    names TTyFormSurface or TTyCustomFormSurface.
Files are read and written as bytes: line endings (CRLF or LF), encoding and a BOM are kept, and
only the lines named above differ. A form without a Surface is left as it is, so a second run
changes nothing.

WHAT IT LEAVES ALONE (reported as SKIPPED; the exit code is then 1)
-------------------------------------------------------------------
The same list the IDE command refuses (TyFormSurfaceDissolveProblem in
source/tyControls.FormSurface.pas):
  1. the form inherits from another form, or the Surface is inherited;
  2. the form holds more than one Surface;
  3. the Surface does not fill the form exactly: not Align = alClient at Left = 0, Top = 0, a
     Width / Height other than the form's ClientWidth / ClientHeight, or the form's own
     BorderWidth, ChildSizing or scroll range;
  4. it is hidden or disabled;
  5. another control (aligned or not, visible or not) sits on the form beside it;
  6. it has a setting its controls inherit or that shows -- here: any property of its own
     beyond Left, Top, Width, Height, ClientWidth, ClientHeight, TabOrder and Align;
  7. it has an event handler (also any property of its own);
  8. the form file names the Surface anywhere else (ActiveControl, an anchor ...).
And, for files: the Surface not directly on the form; no unit beside the form file, no field or
several in it, or code in the unit that uses the Surface; mixed line endings.

--dry-run changes nothing and prints the same report. --self-test runs the built-in cases.
Exit codes: 0 all done, 1 something was skipped, 2 bad arguments or a failed self-test.
"""

import os
import re
import sys
import tempfile

SURFACE_CLASS = 'TTyFormSurface'
SURFACE_UNIT = 'tyControls.FormSurface'
# The Surface's own properties the move keeps the meaning of; any other one (Visible, Enabled,
# Color, ParentColor, Font, ParentFont, ShowHint, ParentShowHint, BiDiMode, ParentBiDiMode,
# Hint, TabStop, PopupMenu, StyleClass, StyleOverride, Cursor, ChildSizing, BorderSpacing,
# BorderWidth, Constraints, AutoSize, an event ...) is in the refusal list of
# TyFormSurfaceDissolveProblem, or is stricter than it.
ALLOWED_PROPS = {'left', 'top', 'width', 'height', 'clientwidth', 'clientheight', 'taborder',
                 'align'}
# Properties only a control writes: a root-level object with one is a control beside the Surface.
CONTROL_PROPS = {'Width', 'Height', 'Align', 'Anchors', 'TabOrder', 'ClientWidth', 'ClientHeight'}
SKIP_DIRS = {'lib', 'backup', '.git'}


class Skip(Exception):
    """The file is left as it is; the message says why."""


# ---------------------------------------------------------------------------------------------
# bytes <-> lines, keeping everything

def split_lines(data):
    """(lines, eol): the text split on its one line ending, decoded as Latin-1 so that every
    byte maps to one character and back (the patterns looked for are ASCII)."""
    crlf = data.count(b'\r\n')
    lf = data.count(b'\n')
    if crlf and crlf != lf:
        raise Skip('mixed line endings')
    if b'\r' in data.replace(b'\r\n', b''):
        raise Skip('mixed line endings')
    eol = '\r\n' if crlf else '\n'
    return data.decode('latin-1').split(eol), eol


def join_lines(lines, eol):
    return eol.join(lines).encode('latin-1')


def indent_of(line):
    return len(line) - len(line.lstrip(' '))


HEADER = re.compile(r'^( *)(object|inherited|inline) ([A-Za-z_][\w]*) *: *([A-Za-z_][\w]*)(?: *\[\d+\])? *$')
PROP = re.compile(r'^( *)([A-Za-z_][\w.]*) = (.*)$')


def strip_quoted(text):
    """A property value without its quoted strings (a caption may say anything)."""
    return re.sub(r"'[^']*'", "''", text)


# ---------------------------------------------------------------------------------------------
# the form file

def convert_lfm(data):
    """(new_data, surface_name, moved_count) or (None, None, 0) when there is no Surface."""
    lines, eol = split_lines(data)
    bom = ''
    if lines and lines[0].startswith('\xef\xbb\xbf'):
        bom = '\xef\xbb\xbf'
        lines[0] = lines[0][3:]
    if not lines or not HEADER.match(lines[0]) or indent_of(lines[0]) != 0:
        raise Skip('not a form file (no root object on the first line)')

    surfaces = []
    for i, line in enumerate(lines):
        m = HEADER.match(line)
        if m and m.group(4).lower() == SURFACE_CLASS.lower():
            surfaces.append((i, m))
    if not surfaces:
        return None, None, 0
    root = HEADER.match(lines[0])
    if root.group(2) != 'object':
        raise Skip('the form inherits from another form (%s)' % root.group(2))
    if len(surfaces) > 1:
        raise Skip('%d Surfaces' % len(surfaces))
    h, m = surfaces[0]
    name = m.group(3)
    if len(m.group(1)) != 2:
        raise Skip('the Surface %s is not directly on the form' % name)
    if m.group(2) != 'object':
        raise Skip('the Surface %s is %s, not the form\'s own' % (name, m.group(2)))

    # The Surface's own end: the first line after the header at the header's indentation.
    end = None
    for k in range(h + 1, len(lines)):
        if lines[k].strip() == '':
            continue
        if indent_of(lines[k]) <= 2:
            end = k
            break
    if end is None or lines[end] != '  end':
        raise Skip('the Surface %s has no end where one is expected' % name)

    # Its own properties: indentation 4 up to the first child at indentation 4; deeper lines are
    # a multi-line value of the property above them.
    first_child = end
    props = {}
    current = None
    for k in range(h + 1, end):
        line = lines[k]
        ind = indent_of(line)
        if line.strip() == '':
            continue
        if ind == 4 and HEADER.match(line):
            first_child = k
            break
        if ind == 4:
            pm = PROP.match(line)
            if not pm:
                raise Skip('line %d of the Surface is not understood: %s' % (k + 1, line.strip()))
            current = pm.group(2).lower()
            props[current] = pm.group(3).strip()
            continue
        if ind > 4 and current is not None:
            props[current] = None   # a value over several lines: never one we allow
            continue
        raise Skip('line %d of the Surface is not understood: %s' % (k + 1, line.strip()))
    for key, value in props.items():
        if key not in ALLOWED_PROPS or value is None:
            raise Skip('the Surface %s has its own %s' % (name, key))
    if props.get('align') != 'alClient':
        raise Skip('the Surface %s is not alClient (Align = %s)' % (name, props.get('align', 'alNone')))
    for key in ('left', 'top'):
        if props.get(key, '0') != '0':
            raise Skip('the Surface %s is not at the form\'s origin (%s = %s)' % (name, key.capitalize(), props[key]))
    # The form's own properties that move or shrink the area the Surface fills: then the Surface
    # is not at the client origin, or not the client's size, and the controls would move.
    root_props = {}
    for k in range(1, len(lines)):
        line = lines[k]
        if indent_of(line) != 2:
            continue
        if HEADER.match(line) or line.strip() == 'end':
            continue
        pm = PROP.match(line)
        if pm:
            root_props[pm.group(2).lower()] = pm.group(3).strip()
    for key, value in root_props.items():
        if key == 'borderwidth' and value != '0':
            raise Skip('the form has a BorderWidth (%s): the Surface is not at the client origin' % value)
        if key.startswith('childsizing.'):
            raise Skip('the form has its own ChildSizing (%s)' % key)
        if key in ('horzscrollbar.range', 'vertscrollbar.range') and value != '0':
            raise Skip('the form has a scroll range (%s)' % key)
    for skey, fkey in (('width', 'clientwidth'), ('height', 'clientheight')):
        if skey in props and fkey in root_props and props[skey] != root_props[fkey]:
            raise Skip('the Surface %s is not the client\'s size (%s = %s, the form\'s %s = %s)'
                       % (name, skey.capitalize(), props[skey], fkey, root_props[fkey]))

    # Everything else in the file: the Surface named anywhere is a reference that would dangle;
    # another control on the form that is aligned or in the tab order would change the layout.
    ref = re.compile(r'(^|[^\w.])' + re.escape(name) + r'($|[^\w])', re.IGNORECASE)
    for k, line in enumerate(lines):
        if h <= k <= end and not (first_child <= k < end):
            continue
        pm = PROP.match(line)
        if pm and ref.search(strip_quoted(pm.group(3))):
            raise Skip('line %d names the Surface: %s' % (k + 1, line.strip()))
    depth_owner = None
    for k in range(1, len(lines)):
        if h <= k <= end:
            continue
        line = lines[k]
        if HEADER.match(line) and indent_of(line) == 2:
            depth_owner = HEADER.match(line).group(3)
            continue
        if indent_of(line) == 2:
            depth_owner = None
            continue
        if depth_owner and indent_of(line) == 4:
            # a control (not a non-visual component, which has only Left / Top): it would be laid
            # out and ordered with the moved controls -- visible or not
            pm = PROP.match(line)
            if pm and pm.group(2) in CONTROL_PROPS:
                raise Skip('another control, %s, sits on the form beside the Surface' % depth_owner)

    # Move the children up one level.
    moved = []
    count = 0
    for k in range(first_child, end):
        line = lines[k]
        if line.strip() == '':
            moved.append(line)
            continue
        if not line.startswith('    '):
            raise Skip('line %d is not indented under the Surface' % (k + 1))
        if indent_of(line) == 4 and HEADER.match(line):
            count += 1
        moved.append(line[2:])
    out = lines[:h] + moved + lines[end + 1:]
    out[0] = bom + out[0]
    return join_lines(out, eol), name, count


# ---------------------------------------------------------------------------------------------
# the unit

TOKEN = re.compile(r"""
    (?P<comment>\{[^}]*\}|\(\*.*?\*\)|//[^\r\n]*)
  | (?P<string>'(?:[^']|'')*')
  | (?P<ident>[A-Za-z_][\w]*(?:\s*\.\s*[A-Za-z_][\w]*)*)
  | (?P<space>\s+)
  | (?P<other>.)
""", re.VERBOSE | re.DOTALL)


def tokens(text):
    """(kind, start, end, text) for everything but space and comments."""
    for m in TOKEN.finditer(text):
        kind = m.lastgroup
        if kind in ('space', 'comment'):
            continue
        yield kind, m.start(), m.end(), m.group(0)


def norm(ident):
    return re.sub(r'\s+', '', ident).lower()


def line_bounds(text, pos, eol):
    start = text.rfind(eol, 0, pos)
    start = 0 if start < 0 else start + len(eol)
    end = text.find(eol, pos)
    end = len(text) if end < 0 else end
    return start, end


def convert_unit(data, name):
    """(new_data, uses_removed)."""
    lines, eol = split_lines(data)
    text = eol.join(lines)
    field = re.compile(r'^\s*' + re.escape(name) + r'\s*:\s*' + SURFACE_CLASS + r'\s*;\s*(//.*)?$',
                       re.IGNORECASE)
    hits = [i for i, l in enumerate(lines) if field.match(l)]
    if not hits:
        raise Skip('the unit declares no field %s: %s' % (name, SURFACE_CLASS))
    if len(hits) > 1:
        raise Skip('the unit declares %s more than once' % name)
    fl = hits[0]
    fstart = sum(len(l) + len(eol) for l in lines[:fl])
    fend = fstart + len(lines[fl])

    toks = list(tokens(text))
    names_class = False
    for kind, s, e, t in toks:
        if kind != 'ident' or fstart <= s < fend:
            continue
        n = norm(t)
        if name.lower() in n.split('.'):
            ln = text.count(eol, 0, s) + 1
            raise Skip('the unit uses %s in code (line %d)' % (name, ln))
        if n in (SURFACE_CLASS.lower(), 'ttycustomformsurface') or \
           n.endswith('.' + SURFACE_CLASS.lower()) or n.endswith('.ttycustomformsurface'):
            names_class = True

    # Remove the field line (with its line ending).
    del lines[fl]
    text = eol.join(lines)
    uses_removed = False
    if not names_class:
        text, uses_removed = remove_from_uses(text, eol)
    return text.encode('latin-1'), uses_removed


def remove_from_uses(text, eol):
    """text without tyControls.FormSurface in its uses clauses; (text, removed)."""
    toks = list(tokens(text))
    i = 0
    while i < len(toks):
        kind, s, e, t = toks[i]
        if kind == 'ident' and norm(t) == 'uses':
            # the clause: identifiers (each maybe `in 'file'`) separated by commas, up to ';'
            j = i + 1
            items = []          # (index of the name token, index of the token after the item)
            while j < len(toks):
                if toks[j][0] != 'ident':
                    break
                start = j
                j += 1
                if j < len(toks) and toks[j][0] == 'ident' and norm(toks[j][3]) == 'in':
                    j += 2
                items.append((start, j))
                if j < len(toks) and toks[j][3] == ',':
                    j += 1
                    continue
                break
            if j >= len(toks) or toks[j][3] != ';':
                i += 1
                continue
            semi = j
            for n, (a, b) in enumerate(items):
                if norm(toks[a][3]) != SURFACE_UNIT.lower():
                    continue
                return cut_item(text, eol, toks, i, items, n, semi), True
            i = semi + 1
            continue
        i += 1
    return text, False


def cut_item(text, eol, toks, uses_i, items, n, semi):
    a, b = items[n]
    name_s = toks[a][1]
    item_e = toks[b - 1][2]
    if len(items) == 1:
        # the only unit: the whole clause goes, and its line when nothing else is on it
        s, e = toks[uses_i][1], toks[semi][2]
        return drop_span(text, eol, s, e)
    if n < len(items) - 1:
        comma_e = toks[b][2]                  # the comma after the item
        next_s = toks[items[n + 1][0]][1]
        ls, le = line_bounds(text, name_s, eol)
        before = text[ls:name_s]
        if text[comma_e:le].strip() == '' or text[comma_e:le].lstrip().startswith('//'):
            # nothing else after it on its line (maybe a comment that goes with it)
            if before.strip() == '':
                return text[:ls] + text[le + len(eol):]          # the whole line
            prev_e = toks[items[n - 1][1]][2] if n > 0 else toks[uses_i][2]
            return text[:prev_e] + text[le:]                    # back to the comma before it
        return text[:name_s] + text[next_s:]                   # up to the next unit
    # the last unit: from the comma before it to the ';'; a comment after the ';' on its line
    # goes with it
    prev_comma_s = toks[items[n - 1][1]][1]
    semi_s, semi_e = toks[semi][1], toks[semi][2]
    _, le = line_bounds(text, semi_s, eol)
    tail = le if text[semi_e:le].lstrip().startswith('//') else semi_e
    return text[:prev_comma_s] + ';' + text[tail:]


def drop_span(text, eol, s, e):
    ls, _ = line_bounds(text, s, eol)
    _, le = line_bounds(text, e, eol)
    if text[ls:s].strip() == '' and text[e:le].strip() == '':
        return text[:ls] + text[le + len(eol):]
    return text[:s] + text[e:]


# ---------------------------------------------------------------------------------------------
# driver

def unit_for(lfm):
    base = os.path.splitext(lfm)[0]
    for ext in ('.pas', '.pp'):
        if os.path.isfile(base + ext):
            return base + ext
    return None


def process(lfm, dry_run, report):
    """'converted' / 'none' / 'skipped'."""
    try:
        with open(lfm, 'rb') as f:
            ldata = f.read()
        new_lfm, name, count = convert_lfm(ldata)
        if new_lfm is None:
            report('no Surface  %s' % lfm)
            return 'none'
        unit = unit_for(lfm)
        if unit is None:
            raise Skip('no unit beside it (.pas or .pp)')
        with open(unit, 'rb') as f:
            udata = f.read()
        new_unit, uses_removed = convert_unit(udata, name)
    except Skip as e:
        report('SKIPPED     %s: %s' % (lfm, e))
        return 'skipped'
    if not dry_run:
        with open(lfm, 'wb') as f:
            f.write(new_lfm)
        with open(unit, 'wb') as f:
            f.write(new_unit)
    report('%s %s: %d control(s) out of %s; %s: field removed, %s' % (
        'would convert' if dry_run else 'converted  ', lfm, count, name, os.path.basename(unit),
        ('%s removed from uses' % SURFACE_UNIT) if uses_removed else 'uses unchanged'))
    return 'converted'


def collect(paths):
    out = []
    for p in paths:
        if os.path.isdir(p):
            for root, dirs, files in os.walk(p):
                dirs[:] = sorted(d for d in dirs if d.lower() not in SKIP_DIRS)
                out.extend(os.path.join(root, f) for f in sorted(files) if f.lower().endswith('.lfm'))
        elif os.path.isfile(p):
            out.append(p)
        else:
            raise SystemExit('no such file or directory: %s' % p)
    return out


def run(paths, dry_run, report=print):
    counts = {'converted': 0, 'none': 0, 'skipped': 0}
    for lfm in collect(paths):
        counts[process(lfm, dry_run, report)] += 1
    report('%s: %d converted, %d without a Surface, %d skipped' % (
        'dry run' if dry_run else 'done', counts['converted'], counts['none'], counts['skipped']))
    return counts


def main(argv):
    args = list(argv)
    if args == ['--self-test']:
        return self_test()
    dry = '--dry-run' in args
    args = [a for a in args if a != '--dry-run']
    if not args or any(a.startswith('-') for a in args):
        print(__doc__.strip().split('\n\n')[0])
        print('usage: python scripts/remove-form-surface.py [--dry-run] <files or directories>...')
        print('       python scripts/remove-form-surface.py --self-test')
        return 2
    counts = run(args, dry)
    return 1 if counts['skipped'] else 0


# ---------------------------------------------------------------------------------------------
# self-test

LFM_PLAIN = """object MainForm: TMainForm
  Left = 0
  Height = 300
  Top = 0
  Width = 400
  Caption = 'Main'
  TitleBar = Bar
  object Surface: TTyFormSurface
    Left = 0
    Height = 300
    Top = 0
    Width = 400
    ClientHeight = 300
    ClientWidth = 400
    TabOrder = 0
    Align = alClient
    object Bar: TTyTitleBar
      Left = 0
      Height = 32
      Top = 0
      Width = 400
      Caption = 'Main'
      Align = alTop
      object ThemeCombo: TTyComboBox
        Left = 200
        Items.Strings = (
          'one'
          'two'
        )
      end
    end
    object Note: TTyLabel
      Left = 8
      Caption = 'A long text '
        + 'over two lines'
    end
    object Grid: TTyStringGrid
      Columns = <
        item
          Title.Caption = 'A'
        end>
    end
  end
  object Ctl: TTyStyleController
    Left = 64
    Top = 48
  end
end
"""

LFM_PLAIN_AFTER = """object MainForm: TMainForm
  Left = 0
  Height = 300
  Top = 0
  Width = 400
  Caption = 'Main'
  TitleBar = Bar
  object Bar: TTyTitleBar
    Left = 0
    Height = 32
    Top = 0
    Width = 400
    Caption = 'Main'
    Align = alTop
    object ThemeCombo: TTyComboBox
      Left = 200
      Items.Strings = (
        'one'
        'two'
      )
    end
  end
  object Note: TTyLabel
    Left = 8
    Caption = 'A long text '
      + 'over two lines'
  end
  object Grid: TTyStringGrid
    Columns = <
      item
        Title.Caption = 'A'
      end>
  end
  object Ctl: TTyStyleController
    Left = 64
    Top = 48
  end
end
"""

PAS = """unit umain;

{$mode objfpc}{$H+}

interface

uses
  %s

type
  TMainForm = class(TTyForm)
    Surface: TTyFormSurface;
    Bar: TTyTitleBar;
  private
  end;

implementation

{$R *.lfm}

end.
"""


def self_test():
    failures = []

    def check(what, cond):
        if not cond:
            failures.append(what)

    def write(d, name, text, eol='\r\n', bom=False):
        data = text.replace('\n', eol).encode('utf-8')
        if bom:
            data = b'\xef\xbb\xbf' + data
        p = os.path.join(d, name)
        with open(p, 'wb') as f:
            f.write(data)
        return p

    def read(p):
        with open(p, 'rb') as f:
            return f.read()

    def quiet(_):
        pass

    def convert_pair(lfm_text, uses, eol='\r\n', bom=False, pas_text=None):
        d = tempfile.mkdtemp(prefix='rfs-')
        lp = write(d, 'umain.lfm', lfm_text, eol, bom)
        pp = write(d, 'umain.pas', pas_text if pas_text is not None else PAS % uses, eol)
        log = []
        counts = run([d], False, log.append)
        return d, lp, pp, counts, log

    # 1. the plain case, CRLF: Surface properties dropped, nesting (strings, lists, collections) kept
    d, lp, pp, c, log = convert_pair(LFM_PLAIN, 'Classes, tyControls.Form, tyControls.FormSurface, tyControls.TyLabel;')
    check('plain: converted', c['converted'] == 1 and c['skipped'] == 0)
    check('plain: form file', read(lp) == LFM_PLAIN_AFTER.replace('\n', '\r\n').encode())
    pas = read(pp).decode()
    check('plain: field gone', 'Surface: TTyFormSurface' not in pas and 'Bar: TTyTitleBar;' in pas)
    check('plain: middle of uses', 'Classes, tyControls.Form, tyControls.TyLabel;\r\n' in pas)
    check('plain: CRLF kept', pas.count('\r\n') == pas.count('\n'))
    # 2. a second run changes nothing
    before = (read(lp), read(pp))
    c2 = run([d], False, quiet)
    check('idempotent: nothing converted', c2['converted'] == 0 and c2['none'] == 1)
    check('idempotent: bytes unchanged', (read(lp), read(pp)) == before)
    # 3. LF and a BOM
    d, lp, pp, c, log = convert_pair(LFM_PLAIN, 'tyControls.FormSurface, Classes;', eol='\n', bom=True)
    check('LF: form file', read(lp) == b'\xef\xbb\xbf' + LFM_PLAIN_AFTER.encode())
    pas = read(pp).decode()
    check('LF: first in uses', '\nuses\n  Classes;\n' in pas and '\r' not in pas)
    # 4. last in uses, with a trailing comment; only unit in uses
    d, lp, pp, c, log = convert_pair(LFM_PLAIN, 'Classes,\n  tyControls.FormSurface;  // the content host')
    pas = read(pp).decode()
    check('last in uses, comment goes with it', '\r\nuses\r\n  Classes;\r\n\r\ntype' in pas)
    d, lp, pp, c, log = convert_pair(LFM_PLAIN, 'Classes, tyControls.Form,\n  tyControls.FormSurface, // the content host\n  tyControls.TyLabel;')
    pas = read(pp).decode()
    check('own line in the middle, comment goes with it',
          'Classes, tyControls.Form,\r\n  tyControls.TyLabel;' in pas and 'content host' not in pas)
    d, lp, pp, c, log = convert_pair(LFM_PLAIN, 'Classes, tyControls.Form, tyControls.FormSurface, // why\n  tyControls.TyLabel;')
    pas = read(pp).decode()
    check('end of a shared line', 'Classes, tyControls.Form,\r\n  tyControls.TyLabel;' in pas)
    only = PAS.replace('uses\n  %s\n', 'uses\n  Classes;\n') .replace('implementation\n', 'implementation\n\nuses\n  tyControls.FormSurface;\n')
    d, lp, pp, c, log = convert_pair(LFM_PLAIN, None, pas_text=only)
    pas = read(pp).decode()
    check('the only unit of a clause: the clause goes',
          'implementation\r\n\r\n\r\n{$R' in pas and 'FormSurface' not in pas)
    # 5. the uses stays when the unit still names the Surface classes
    keep = PAS % 'Classes, tyControls.FormSurface;'
    keep = keep.replace('  private\n', '  private\n    FOther: TTyCustomFormSurface;\n')
    d, lp, pp, c, log = convert_pair(LFM_PLAIN, None, pas_text=keep)
    check('uses kept while the class is named', 'tyControls.FormSurface;' in read(pp).decode())
    # 6. a file without a Surface is untouched, byte for byte
    d = tempfile.mkdtemp(prefix='rfs-')
    lp = write(d, 'umain.lfm', LFM_PLAIN_AFTER)
    pp = write(d, 'umain.pas', PAS % 'Classes;')
    before = (read(lp), read(pp))
    c = run([d], False, quiet)
    check('no Surface: reported', c['none'] == 1)
    check('no Surface: untouched', (read(lp), read(pp)) == before)
    # 7. skipped: not alClient, a property of its own, the unit using it, an inherited form,
    #    an aligned control beside it; nothing written, exit code 1
    cases = [
        ('not alClient', LFM_PLAIN.replace('    Align = alClient\n', '    Align = alLeft\n'), PAS % 'Classes;'),
        ('an event of its own', LFM_PLAIN.replace('    TabOrder = 0\n', '    OnClick = SurfaceClick\n'), PAS % 'Classes;'),
        ('not at the origin', LFM_PLAIN.replace('    Top = 0\n    Width = 400\n    ClientHeight', '    Top = 8\n    Width = 400\n    ClientHeight'), PAS % 'Classes;'),
        ('the unit uses it', LFM_PLAIN, (PAS % 'Classes;').replace('{$R *.lfm}\n', '{$R *.lfm}\n\nprocedure TMainForm.X;\nbegin\n  Surface.Color := 0;\nend;\n')),
        ('an inherited form', LFM_PLAIN.replace('object MainForm', 'inherited MainForm'), PAS % 'Classes;'),
        ('an aligned control beside it', LFM_PLAIN.replace('  object Ctl: TTyStyleController\n    Left = 64\n', '  object Ctl: TTyPanel\n    Align = alBottom\n'), PAS % 'Classes;'),
        ('named elsewhere', LFM_PLAIN.replace("  Caption = 'Main'\n  TitleBar", "  Caption = 'Main'\n  ActiveControl = Surface\n  TitleBar"), PAS % 'Classes;'),
        ('no field', LFM_PLAIN, (PAS % 'Classes;').replace('    Surface: TTyFormSurface;\n', '')),
        ('the form\'s BorderWidth', LFM_PLAIN.replace("  TitleBar = Bar\n", "  BorderWidth = 10\n  TitleBar = Bar\n"), PAS % 'Classes;'),
        ('the form\'s ChildSizing', LFM_PLAIN.replace("  TitleBar = Bar\n", "  ChildSizing.LeftRightSpacing = 8\n  TitleBar = Bar\n"), PAS % 'Classes;'),
        ('the form\'s scroll range', LFM_PLAIN.replace("  TitleBar = Bar\n", "  AutoScroll = True\n  VertScrollBar.Range = 2000\n  TitleBar = Bar\n"), PAS % 'Classes;'),
        ('not the client\'s size', LFM_PLAIN.replace("  TitleBar = Bar\n", "  ClientHeight = 280\n  ClientWidth = 400\n  TitleBar = Bar\n"), PAS % 'Classes;'),
    ]
    # The refusal list of TyFormSurfaceDissolveProblem, one case per entry (3: above).
    surface_prop = lambda text: LFM_PLAIN.replace('    TabOrder = 0\n', '    TabOrder = 0\n' + text)
    cases += [
        ('1. an inherited Surface', LFM_PLAIN.replace('  object Surface: TTyFormSurface', '  inherited Surface: TTyFormSurface'), PAS % 'Classes;'),
        ('2. two Surfaces', LFM_PLAIN.replace('  object Ctl: TTyStyleController\n    Left = 64\n    Top = 48\n  end\n',
                                              '  object Surface2: TTyFormSurface\n    Align = alClient\n  end\n'), PAS % 'Classes;'),
        ('4. hidden', surface_prop('    Visible = False\n'), PAS % 'Classes;'),
        ('4. disabled', surface_prop('    Enabled = False\n'), PAS % 'Classes;'),
        ('5. a hidden aligned control beside it', LFM_PLAIN.replace('  object Ctl: TTyStyleController\n    Left = 64\n',
                                              '  object Ctl: TTyPanel\n    Visible = False\n    Align = alBottom\n'), PAS % 'Classes;'),
        ('5. a plain control beside it', LFM_PLAIN.replace('  object Ctl: TTyStyleController\n    Left = 64\n',
                                              '  object Ctl: TTyLabel\n    Left = 64\n    Width = 40\n'), PAS % 'Classes;'),
        ('6. Color', surface_prop('    Color = clRed\n'), PAS % 'Classes;'),
        ('6. ParentColor', surface_prop('    ParentColor = False\n'), PAS % 'Classes;'),
        ('6. ParentFont', surface_prop('    Font.Height = -16\n    ParentFont = False\n'), PAS % 'Classes;'),
        ('6. ParentShowHint', surface_prop('    ParentShowHint = False\n'), PAS % 'Classes;'),
        ('6. ParentBiDiMode', surface_prop('    BiDiMode = bdRightToLeft\n    ParentBiDiMode = False\n'), PAS % 'Classes;'),
        ('6. Hint', surface_prop("    Hint = 'x'\n"), PAS % 'Classes;'),
        ('6. TabStop', surface_prop('    TabStop = True\n'), PAS % 'Classes;'),
        ('6. PopupMenu', surface_prop('    PopupMenu = Menu1\n'), PAS % 'Classes;'),
        ('6. StyleClass', surface_prop("    StyleClass = 'x'\n"), PAS % 'Classes;'),
        ('6. StyleOverride', surface_prop("    StyleOverride = 'padding: 2px;'\n"), PAS % 'Classes;'),
        ('6. Cursor', surface_prop('    Cursor = crHandPoint\n'), PAS % 'Classes;'),
        ('6. ChildSizing', surface_prop('    ChildSizing.LeftRightSpacing = 4\n'), PAS % 'Classes;'),
        ('8. an anchor to it', LFM_PLAIN.replace("      Left = 8\n      Caption = 'A long text '",
                                                 "      Left = 8\n      AnchorSideLeft.Control = Surface\n      Caption = 'A long text '"), PAS % 'Classes;'),
    ]
    for what, lfm_text, pas_text in cases:
        d = tempfile.mkdtemp(prefix='rfs-')
        lp = write(d, 'umain.lfm', lfm_text)
        pp = write(d, 'umain.pas', pas_text)
        before = (read(lp), read(pp))
        log = []
        c = run([d], False, log.append)
        check('skipped: ' + what, c['skipped'] == 1 and log[0].startswith('SKIPPED'))
        check('skipped, untouched: ' + what, (read(lp), read(pp)) == before)
        check('skipped, exit code 1: ' + what, main([d]) == 1)
    # 8. --dry-run writes nothing and says what it would do
    d = tempfile.mkdtemp(prefix='rfs-')
    lp = write(d, 'umain.lfm', LFM_PLAIN)
    pp = write(d, 'umain.pas', PAS % 'tyControls.FormSurface;')
    before = (read(lp), read(pp))
    log = []
    c = run([d], True, log.append)
    check('dry run: reported', c['converted'] == 1 and log[0].startswith('would convert'))
    check('dry run: untouched', (read(lp), read(pp)) == before)
    # 9. lib directories are not searched
    d = tempfile.mkdtemp(prefix='rfs-')
    os.makedirs(os.path.join(d, 'lib', 'x86_64-win64'))
    write(os.path.join(d, 'lib', 'x86_64-win64'), 'umain.lfm', LFM_PLAIN)
    check('lib not searched', sum(run([d], True, quiet).values()) == 0)

    for f in failures:
        print('FAIL', f)
    print('self-test: %d failure(s)' % len(failures))
    return 2 if failures else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
