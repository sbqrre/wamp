# 把 WAMP 接入有序消息传输

## 一条连接一个会话

每个客户端创建一个 `Client::new()`，每个 Realm 创建一个 `Router::new(realm, entropy)`。两者都保留内存状态，由宿主串行驱动。输入是完整 JSON 文本，输出是消息或动作。请先按序处理本轮输出，再提交下一条输入。不要在处理动作前修改消息内的数组或字典。

1. 传输建立时，宿主为连接分配本地整数标识，调用 `router.attach(link)`。同一时刻不能复用该标识。
2. 发送 `client.join("lab").encode()`。客户端声明四种角色。路由器校验首包和 Realm，返回含 Broker、Dealer 角色的 WELCOME，或返回 ABORT 后关闭。客户端在 `Established` 状态才可提交请求。
3. 路由端把每条文本交给 `router.receive(link, text)`。对每个 `Send(dest, msg)`，向 **dest** 发送 `msg.encode()`。对每个 `Close(dest)`，关闭对应传输。输出可能发往其他连接。
4. 客户端调用 `client.receive(text)`。先发送 `Reaction.reply` 中的消息，再处理 `received`。若状态变成 `Closed`，发送完成后关闭连接。收到 INVOCATION 时，用 `client.procedure(reg)` 查过程名，用 `respond` 回送一次结果或错误。
5. 客户端用 `leave()`、路由端用 `shutdown(link)` 发起关闭。主动方进入 `Closing` 等待 GOODBYE，忽略在途业务消息。被动方回复一次 GOODBYE。ABORT 永不应答。宿主应给关闭握手设置超时。
6. 断线时分别调用 `client.disconnect()` 和 `router.detach(link)`，转发清理产生的动作。两者均可重复调用。重连创建新客户端，路由端重新 attach。

示例只监听回环地址，单条消息上限 1 MiB。WebSocket 握手缺少 `wamp.2.json` 时拒绝连接，二进制帧触发协议终止。外部部署应使用 WSS 并验证证书。路由器能够读到业务数据。宿主负责连接配额、队列背压、超时和访问控制。

## 线上类型

| 类别 | 消息代码 |
| --- | --- |
| 会话和错误 | HELLO 1、WELCOME 2、ABORT 3、GOODBYE 6、ERROR 8 |
| 发布与订阅 | PUBLISH 16、PUBLISHED 17、SUBSCRIBE 32、SUBSCRIBED 33、UNSUBSCRIBE 34、UNSUBSCRIBED 35、EVENT 36 |
| 远程调用 | CALL 48、RESULT 50、REGISTER 64、REGISTERED 65、UNREGISTER 66、UNREGISTERED 67、INVOCATION 68、YIELD 70 |

`Message` 的构造参数按线上次序排列。ERROR 和 RESULT 的构造器名为 `ErrorReply`、`ResultReply`。只有编解码器额外识别 CHALLENGE 4 和 AUTHENTICATE 5。单帧通过 `decode` 不能说明它符合当前会话阶段或请求序号。

| Payload | 消息末尾 | 行为 |
| --- | --- | --- |
| `Absent` | 无 | 无参数时优先选用 |
| `Args([1])` | `,[1]` | 只传位置参数 |
| `Keywords([1], {"k":2})` | `,[1],{"k":2}` | 位置和关键字参数 |
| `Keywords([], {"k":2})` | `,[],{"k":2}` | 仅关键字参数 |

解码会保留显式空数组和空字典。字典拒绝重复键。Options 和 Details 的键名须匹配 [WAMP §3.1](https://wamp-proto.org/wamp_latest_ietf.html#name-extensibility) 的命名规则。符合语法的未知字段可往返保留，不改变路由行为。应用二进制数据通过 `binary(bytes)` 和 `unbinary(value)` 转换，NUL 前缀标记 Base64。扩展信封 `Opaque` 仅供编解码检查，`bytes()` 可取其中字节。基础会话未协商载荷透传，收到此类发布即中止会话。JSON 中以 NUL 开头的字节串不能充当 URI。

`valid_uri` 默认校验宽松语法，接受大写、连字符及 Unicode，拒绝空段、空白和 `#`。可用 `strict=true` 检查推荐的小写字母、数字、下划线形式。应用目的地额外禁用首段 `wamp`，协议原因 URI 可使用保留命名空间。

## 三类编号

所有协议 ID 均为 1 到 9007199254740992 的整数，内部用 Int64。JSON 解码保留数字原文并与整数表示对照，因此 `1.0`、`1e0` 和被二进制浮点舍入到上界的越界整数均会被拒绝。

- **全局** 会话和发布编号来自注入的均匀 UInt64 随机源。取低 53 位加一，遇到活动会话编号重抽，连续 32 次冲突会终止处理。示例用 Node crypto.randomBytes。确定性计数器仅用于测试。
- **路由器** 订阅和注册共享资源编号空间。相同主题复用订阅号，按会话维护成员。注册只允许一个拥有者。
- **会话** 客户端的六类请求共用一个计数器。Dealer 发给每个 Callee 的 INVOCATION 使用独立计数器。各方向从 1 起，达到上界后回到 1。镜像回复不消耗序号。每个请求都要按分配顺序发出，发送失败应结束本次会话。

## 关联与失败处理

默认发布不返回成功或业务错误。指定 `acknowledge=true` 才会收到 PUBLISHED 或 ERROR。即使发布者订阅了同一主题，也不会收到自己发布的事件。事件按发布顺序入队。订阅确认先于首个事件，注册确认先于首次调用。

Dealer 按目标会话和 INVOCATION 编号查找原始 CALL。结果可以逆序到达。Callee 使用 `respond(id, payload, error_uri="app.failed")` 返回业务错误，Dealer 保留原因和参数，把请求类型及编号还原到 Caller 的 CALL。Caller 先离开时丢弃迟到的最终回复。Callee 先离开时，依照 [RPC 断线条款](https://github.com/wamp-proto/wamp-proto/blob/6b39f053a6c05e19928cbe9cbf3f553dbe6615f5/rfc/text/basic/remote_procedure_call.md#callee-leaving-during-an-rpc-invocation-rpc-callee-leaving)返回 `wamp.error.cancelled`。

独立解码器拒绝无效 URI。路由器先校验结构和请求顺序，对可关联的无效目的地返回 `wamp.error.invalid_uri`，未确认发布保持静默。重复 HELLO、请求跳号、未知调用回复、非法帧等协议错误产生 `wamp.error.protocol_violation` ABORT 并清理会话。对于传输层发现的帧错误，可直接调用 `router.violation(link)`。
