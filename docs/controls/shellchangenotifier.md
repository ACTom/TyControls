# TTyShellChangeNotifier

## 概述

`TTyShellChangeNotifier` 是一个非可视组件：盯住一个文件夹，里面有文件或文件夹新建、删除、改名、写入时，
在**主线程**上告诉你，并且尽量说清楚是哪一项、发生了什么。对应 VCL 的 `TShellChangeNotifier`
(LCL 没有这个组件)。Shell 列表和 Shell 树的 `AutoRefresh` 用的就是它。

每个工作中的通知器有一个后台线程，等平台自己的机制：

| 平台 | 机制 | 能说清楚的 |
|---|---|---|
| Windows | `ReadDirectoryChangesW` | 哪一项，新建 / 删除 / 修改 / 改名(含旧名) |
| Linux | inotify | 同上;`WatchSubTree` 时每个子文件夹一个监视，新建的子文件夹也会补上 |
| macOS、BSD | kqueue | 只知道"这个文件夹变了",一律报 `sckChanged`;`WatchSubTree` 只管 `Root` 本身 |
| 其他 | 无 | `Watching` 恒为 `False`,不触发 |

Linux 和 macOS 的实现只做了交叉编译检查，没有在真机上跑过。

## 用法

```pascal
uses tyControls.ShellChangeNotifier;

Watcher := TTyShellChangeNotifier.Create(Self);
Watcher.Root := 'D:\Inbox';
Watcher.WatchSubTree := False;
Watcher.OnChange := @InboxChanged;

procedure TForm1.InboxChanged(Sender: TObject; const AChanges: TTyShellChanges);
var
  i: Integer;
begin
  for i := 0 to High(AChanges) do
    case AChanges[i].Kind of
      sckAdded:   Memo1.Lines.Add('新建 ' + AChanges[i].Path);
      sckRemoved: Memo1.Lines.Add('删除 ' + AChanges[i].Path);
      sckRenamed: Memo1.Lines.Add(AChanges[i].OldPath + ' 改名为 ' + AChanges[i].Path);
    else
      Memo1.Lines.Add('有变化:' + AChanges[i].Path);
    end;
end;
```

也可以直接从组件面板(TyControls Data Views 页)拖到窗体上，在对象查看器里设置。

## 属性 / 事件

| 成员 | 说明 |
|---|---|
| `Root: string` | 盯哪个文件夹。不是文件夹的路径不算错，只是不盯(`Watching` 为 `False`),比如暂时没插上的盘。改它会重新开始。 |
| `WatchSubTree: Boolean` | 是否连下面的子文件夹一起盯。默认 `True`,同 VCL。 |
| `NotifyFilters: TTyNotifyFilters` | 盯哪些变化:`nfFileNameChange`、`nfDirNameChange`、`nfAttributeChange`、`nfSizeChange`、`nfWriteChange`、`nfSecurityChange`,和 VCL 同名同值。默认是文件名和文件夹名两项(同 VCL)。只有 Windows 分得这么细;inotify 按名字、大小写入、属性三组来分;kqueue 不分。 |
| `Active: Boolean` | 是否在盯。默认 `True`:放到窗体上就是为了盯,VCL 的那个连开关都没有，有 `Root` 就开始盯。设计期永远不盯。 |
| `Latency: Integer` | 收到第一条变化后再攒多少毫秒，一起交给 `OnChange`。默认 100;0 表示平台交来一批就送一批。 |
| `Watching: Boolean` | 只读：现在是否真的在盯(`Active`、`Root` 是文件夹、平台有实现、平台也答应了)。用它区分"没变化"和"根本没在盯"。 |
| `OnChange(Sender, AChanges)` | 在主线程上触发。`AChanges` 按发生顺序排列，重复的合并掉，至少一条。 |
| `DeliverPending` | 立刻把已经排队的变化交出去，不等主循环。给不跑消息循环的程序和测试用。 |

`TTyShellChange` 的三个字段:

| 字段 | 说明 |
|---|---|
| `Kind` | `sckAdded` 新建(或移进来)、`sckRemoved` 删除(或移出去)、`sckModified` 内容/大小/时间/属性变了、`sckRenamed` 改名、`sckChanged` 平台没说是什么(kqueue 一律如此;其他平台在一次变化太多、缓冲装不下时也会这样),这时把 `Path` 那个文件夹重新读一遍。 |
| `Path` | 那一项的完整路径;`sckChanged` 时是文件夹。 |
| `OldPath` | 只有 `sckRenamed` 有：改名前的完整路径。 |

## 关键设计

- **事件一定在主线程上。** 后台线程只负责等待和攒批，攒够 `Latency` 毫秒后用 `TThread.Queue` 交给主线程，
  一次只排一个;上一批还没交出去时到的变化直接并进去。所以复制一千个文件也只是几次 `OnChange`,
  而且处理函数里可以放心地碰界面。前提是主线程在跑消息循环(LCL 程序本来就在跑;控制台程序要自己调 `CheckSynchronize`)。
- **打开后立刻生效。** 设置 `Active` / `Root` 时，会等后台线程把监视真正建好再返回(最多 5 秒),
  紧接着发生的变化不会因为线程还没起来而漏掉。
- **盯着的文件夹照样能删、能改名。** Windows 上打开目录时带了全部共享方式。文件夹自己没了时报一条
  `sckChanged`(路径是这个文件夹),然后不再盯。
- **盯着的文件夹上面的文件夹改不了名、挪不走(Windows)。** 打开目录句柄会锁住它的上级路径：
  被盯文件夹的任何一级上级，在资源管理器里也改不了名、挪不动(系统报"拒绝访问"),停掉通知器才行。
  VCL 的 `TShellChangeNotifier` 也一样。
- **停掉就安静。** `Active := False` 之后，已经在路上的那一批也会丢掉，不会再触发。销毁时先停线程，再撤掉还在排队的那次投递。

## 消费者

[TTyShellListView](shelllistview.md) 和 [TTyShellTreeView](shelltreeview.md) 的 `AutoRefresh`。
文件对话框以后也会用它。
