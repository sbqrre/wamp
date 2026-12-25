# sbqrre/wamp

[![CI](https://github.com/sbqrre/wamp/actions/workflows/ci.yml/badge.svg)](https://github.com/sbqrre/wamp/actions/workflows/ci.yml)

用 MoonBit 在同一条连接上订阅事件、发布消息、提供过程和发起 RPC。库提供 WAMP v2 Basic Profile 的 20 种消息、JSON 编解码、客户端和单 Realm 内存路由器。核心只依赖 MoonBit 标准库，不读写网络，也不使用系统时钟。

| 使用场景 | 消息如何流转 | 可运行的验证 |
| --- | --- | --- |
| 设备监控 | 网关发布读数，控制台订阅更新，发现异常后在同一会话调用设备自检 | [双客户端示例](#两个客户端一次发布和一次调用)演示先接收事件再取回调用结果 |
| 异步任务调度 | 调度端提交两次调用，工作节点先完成第二次，路由器按编号将结果交还给对应请求 | [路由测试](routing_wbtest.mbt)覆盖逆序返回和工作节点断线 |
| 跨语言联调 | 客户端仅用关键字参数调用回显服务，核对返回值及参数位置 | [官方向量](official_wbtest.mbt)和[公开接口测试](exchange_test.mbt)验证线上编码和请求关联 |

例如，只用关键字参数调用 `demo.echo` 时，线上消息是 `[48,1,{},"demo.echo",[],{"answer":42}]`。空数组保留了位置参数的槽位。下面的测试可以直接放进本仓库根目录的 `example_test.mbt` 运行。

```moonbit
test "keyword-only call" {
  let frame = @wamp.Message::Call(1, {}, "demo.echo", Keywords([], { "answer": 42 }))
  let text = frame.encode()
  assert_eq(text, "[48,1,{},\"demo.echo\",[],{\"answer\":42}]")
  assert_true(@wamp.decode(text) == frame)
}
```

## 在本机运行

安装 [MoonBit](https://www.moonbitlang.com/download)、Git 和 Node.js 24（含 npm）。CI 检查编译器不低于 1.0.0-rc1，本地验证使用 moonc 1.0.0-rc2、moon 0.1.20261207。Native 测试需要平台 C 工具链，Windows 可使用 Visual Studio Build Tools 的 C++ 工作负载。

```sh
git clone https://github.com/sbqrre/wamp.git
cd wamp
moon version --all
moon fmt --check
moon check --deny-warn
moon test --target all
moon build
```

[moon.mod](moon.mod) 是唯一的模块清单。CI 校验模块名称、仓库地址、版本、描述和 README，并比对 LICENSE 与 [Apache-2.0 官方文本](https://www.apache.org/licenses/LICENSE-2.0.txt)的 SHA-256。当前版本可直接克隆构建，尚未发布到 Mooncakes。

### 两个客户端，一次发布和一次调用

```sh
moon check --target js --deny-warn
moon build --target js --release
npm ci --prefix examples --ignore-scripts
node --test examples/transport.test.mjs
node examples/client.mjs --local
```

最后一条命令在回环地址启动临时 WebSocket 服务。第一个客户端订阅 `demo.greeting` 主题并注册 `demo.echo` 过程。第二个客户端发布问候，收到发布确认后，用关键字参数调用回显过程。两个会话完成关闭握手后进程自动退出。

```text
EVENT 你好
RESULT answer=42
GOODBYE x 2
```

也可以在两个终端分别运行 `node examples/server.mjs` 和 `node examples/client.mjs`。默认地址为 `ws://127.0.0.1:8080`，两端可用环境变量 `PORT` 指定同一端口。服务使用 Realm `lab`，握手要求 `wamp.2.json`，每条文本消息承载一条 WAMP 消息。服务端用 Ctrl+C 退出。

## 从哪一层接入

| 需求 | 接口与示例 |
| --- | --- |
| 检查单条 JSON 消息或构造测试帧 | [Message、Payload](message.mbt) 与 [decode、encode](codec.mbt) |
| 维护应用端会话 | [Client](client.mbt) 的 `join`、`request`、`receive`、`respond`、`leave` |
| 把多条连接接入同一 Realm | [Router](router.mbt) 返回有序的 `Send` 和 `Close`，分别由 [Broker](broker.mbt) 和 [Dealer](dealer.mbt) 路由 |
| 更换传输或接入自己的事件循环 | [MoonBit 桥接示例](examples/bridge) 和 [WebSocket 适配器](examples/server.mjs) |
| 对照一次完整请求和回包 | [只用公开 API 的双向调用测试](exchange_test.mbt) |

对外只有一个库包 `sbqrre/wamp`，可在 `moon.pkg` 用 `import { "sbqrre/wamp" }` 引入已加入模块依赖的库。[公开签名](pkg.generated.mbti)列出全部类型和方法。[接入手册](docs/protocol.md)说明连接、编号、路由、失败处理和传输责任。内部包 `internal/fields` 负责字段级校验。只有 `examples/bridge` 限定 JS，示例的 WebSocket 依赖 `ws` 使用 MIT 许可。

## 验证覆盖

单独核验上游用例可运行 `moon test official_wbtest.mbt --target all`。完整测试使用前面的 `moon test --target all`，每个后端 126 项。测试集随仓库提供，不需要联网下载规范。

| 文件 | 项数 | 核验内容 |
| --- | ---: | --- |
| [official_wbtest.mbt](official_wbtest.mbt) | 98 | 31 条序列化样本的 52 种 JSON 表示、39 条合法原始消息、28 条预期错误 |
| [boundary_wbtest.mbt](boundary_wbtest.mbt) | 11 | 可选参数组合、URI、整数词法、布尔值、二进制和客户端边界 |
| [routing_wbtest.mbt](routing_wbtest.mbt) | 13 | 双向回绕、握手、主题成员、顺序、断线清理、交叉调用、请求归属和随机源碰撞 |
| [exchange_test.mbt](exchange_test.mbt) | 4 | 双向 RPC、跨会话错误回复、嵌套二进制和角色特性类型 |

另有 9 项 [WebSocket 回环测试](examples/transport.test.mjs)，由 Node.js 单独运行。6 项服务端测试验证子协议协商、二进制消息、重复 HELLO 和关闭流程。3 项客户端测试验证非法帧处理和收到 ABORT 后静默关闭。

向量测试名中的文件名和从 1 开始的序号对应上游 `samples`。正例核对结构化字段和往返值，有 JSON 字节参考的还要求输出匹配所列编码之一。每条反例必须抛出 `ProtocolViolation` 且诊断包含上游指定字段。

### 范围和互操作

支持 JSON、精确订阅、精确注册、普通 RPC、可确认发布。未实现 MessagePack、CBOR、Advanced Profile（认证、通配与前缀订阅、渐进结果、调用取消等）、路由器互联或集群。官方 basic 目录还包含认证帧及扩展字段。编解码器能验证这些样本，Basic 会话不协商或执行扩展。

使用 Autobahn Python 26.11.2 的 JsonSerializer 对照，52 种 JSON 表示的解码值一致。两个 Python 对端与本示例路由器交换了 31 帧，覆盖发布订阅、乱序 RPC 成功与错误、注销、关闭和 Realm 拒绝。另有 4 条合法的扩展字段检查在原始 `wmsg` 中用十六进制字符串表示字节，直接交给 Autobahn 的 JSON 解码器会被拒绝。外部对照按 WAMP JSON 的 NUL + Base64 约定表示这些字节后，67 条字段检查的接受或拒绝结果一致。仓库测试直接使用原始 `wmsg`。

## 实现与许可

Copyright 2026 sbqrre

本项目独立设计并用 MoonBit 从零实现，未复制上游源码。库、测试逻辑和示例采用 [Apache-2.0](LICENSE)。AI 参与接口设计、实现和测试。

- 协议依据为 [wamp-proto 基础规范](https://github.com/wamp-proto/wamp-proto/tree/6b39f053a6c05e19928cbe9cbf3f553dbe6615f5/rfc/text/basic)。根据[上游声明](https://github.com/wamp-proto/wamp-proto/blob/6b39f053a6c05e19928cbe9cbf3f553dbe6615f5/LEGAL.md)，规范采用 CC BY-SA 3.0，规范内代码示例采用 BSD-2-Clause。
- [官方测试向量](https://github.com/wamp-proto/wamp-proto/tree/6b39f053a6c05e19928cbe9cbf3f553dbe6615f5/testsuite/singlemessage/basic) 版权所有 © typedef int GmbH 及贡献者。按[测试套件许可说明](https://github.com/wamp-proto/wamp-proto/blob/6b39f053a6c05e19928cbe9cbf3f553dbe6615f5/testsuite/README.md#license)，转换为 MoonBit 测试字面量的输入和预期数据继续采用 [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/)。转换保留 JSON 样本、字段和预期判定，未引入其他序列化器的数据。
- [Autobahn Python](https://github.com/crossbario/autobahn-python/tree/484eb433b4e016cb8ac98bc1367a0776e4614137) 采用 MIT 许可，仅作外部协议对照，不是库依赖。
