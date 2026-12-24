# diag — 纯 Racket 汽车诊断协议库

[English](README.md) · **中文**

`diag` 是家族诊断包：家族 ECU 工具线（工作台与刷写器）共享的汽车诊断
协议层——两个产品用同一种方式说字节。

当前交付：

- **`diag/isotp`** — ISO 15765-2（ISO-TP）：经典 8 字节 CAN 与 CAN FD
  的分帧编解码（单帧/首帧/连续帧/流控帧、SF 与 FF 转义、STmin），
  以及任意 `can-bus` 之上的网络层 **endpoint**——多帧传输、流控与
  块大小、STmin 节拍、N_Bs 超时、串行化发送门闩（半双工，绝不交叉）。
- **`diag/transport`** — 诊断层绑定的总线抽象（`gen:can-bus`）与进程内
  **模拟 CAN 段**（每个发送帧扇出给所有端口、含发送者——帧精确，
  协议状态机在无硬件条件下走真实代码路径）。具体 OS/厂商运输
  （SocketCAN、PCAN）在各自产品树里实现该泛型。
- **`diag/uds`** — ISO 14229（UDS）：服务与 NRC 名称表、常用服务的
  请求构造器（会话、安全访问、DID 读写、例程控制、下载/传输/退出、
  ECU 复位、DTC 读取与清除）、DTC 记录解析器，以及带 P2/P2* 时序与
  NRC 0x78（responsePending）处理的客户端事务状态机。
- **`diag/support`** — 中性支撑面：精确毫秒时钟、十六进制序列化
  （接受 0x 前缀与内部分隔符）、协作式取消令牌、`exn:diag` 错误层级。

全部纯 Racket 实现：无 FFI、无系统依赖。协议层抽取自 FlashPilot 经
过实战检验的实现（跑通其模拟 ECU 与刷写全流程的 C# 移植核心）；
编解码与原实现逐字节一致。

## 安装

```
raco pkg install https://github.com/turlamai-labs/diag.git
```

或从检出目录：

```
raco pkg install --link /path/to/diag
```

## 用法

```racket
(require diag)

;; 经典 CAN 上的 ISO-TP 单帧（补齐到 8 字节）
(encode-single '(#x22 #xF1 #x90))
;; => '(#x03 #x22 #xF1 #x90 0 0 0 0)

;; UDS 请求：ReadDataByIdentifier 0xF190
(uds-read-did #xF190)
;; => '(#x22 #xF1 #x90)

;; 任意传输对（两个 thunk）上的客户端状态机
(define client (make-uds-client send-request receive-response))
(uds-require-positive client (uds-diagnostic-session uds-session-extended))
```

## 设计说明

- **字节保真优先于优雅。** 协议层是成熟代码的移植；原实现有的怪癖
  一并随行，直到真机测试证明它错了。一个没有硬件证据就「修正」线上
  行为的协议库是负债。
- **中性错误面。** 协议层抛 `exn:diag` 类型。需要自有错误契约的产品
  在自己的边界捕获并转抛——绝不反向依赖。
- **用字节表，不用字节串。** 协议层交换字节表（汽车 PDU 很小；血统
  是 C# 移植，整条家族栈统一这个形状）。

## 许可

AGPL-3.0（抽取代码为 AGPL 血统）。
