# RL78_F24_ISP_Boot_loader_UART_app 使用與架構

[專案首頁](../README.zh-TW.md) · [English entry](../README.md)

UART ISP Application，提供執行狀態與返回 Boot 的控制流程。

## 第一次使用

1. 以燒錄器安裝 Boot 專案的 `DefaultBuild/boot0000_1FFF.hex`。
2. 離開 Debug 並拔除 E2 Lite，以 standalone 執行。
3. 完成 Tool 的 **Open + Probe Host**，選擇 **UART / Xmodem → UART ISP**。
4. 載入 App 專案的 `DefaultBuild/RL78_F24_ISP_Boot_loader_UART_app_update.bin`。
5. 執行 **Discover Target**。目前為 App 時先執行 **Enter Boot**。
6. 執行 **Start Device Update**。完成條件為 END/EOT、App 啟動及全部 256 bytes installed metadata 一致。

## 接線與建置

| 項目 | 設定 |
| --- | --- |
| MCU | RL78/F24，R7F124FPJ5xFB |
| 時脈 | X1 4 MHz，CPU 40 MHz |
| 資料 UART1 | TX P74／RX P75，115200，8-N-1 |
| 診斷 UART0 | TX P15／RX P16，115200，8-N-1 |
| 本專案交付檔 | `DefaultBuild/RL78_F24_ISP_Boot_loader_UART_app_update.bin` |

TX/RX 交叉連接，並使用共地與相容邏輯電壓。
以 CS+ 開啟 `RL78_F24_ISP_Boot_loader_UART_app.mtpj`，執行 Build／Rebuild。
Smart Configurator 設定變更後先 Generate Code，再 Rebuild。
App-only 建置不需要配對 Boot checkout。

## 前景服務與中斷分工

`main.c` 與選定 startup adapter 呼叫 `hardware_init()`，再持續呼叫 `loop()`。
UART RX ISR 收集有限資料，封包解析與回覆由前景執行。

```mermaid
flowchart TD
  accTitle: F24 UART App 返回 Boot
  accDescr: App 消費 Boot 交接標記後初始化。ENTER 須先完整送出回覆，再寫入 RAM 返回 Boot 標記並 Reset。
  A[Boot 驗證後交接 App] --> B[消費 RAM 交接標記與初始化]
  B --> C[loop 處理通訊與應用工作]
  C --> D{收到 ENTER}
  D -->|否| C
  D -->|是| E{完整回覆送出成功}
  E -->|否| C
  E -->|是| F[寫入 RAM 返回 Boot 標記]
  F --> G[Reset 由 Boot 等待更新]
```

## 資料驗證與 RAM 交接

UART ISP 使用有框架的控制與資料封包，檢查長度、順序與 CRC32。

Boot 在 START 前核對 MCU、分區與 metadata。資料依序接收，END 檢查完整長度、CRC32、metadata 與 App 向量。完整驗證後才重啟 App。

Boot 與 App 使用 `boot_app_handoff.h` 保留 RAM，區分返回 Boot、更新完成及 App 交接。IRQ 所有權使用 AA／55。 App 收到 ENTER 後先送出完整回覆，再寫入 `BOOT_APP_RESET_TO_BOOT_SIGNATURE` 並 Reset。

## 限制與結果判讀

- Boot 為 8 KiB，App 起點為 `0x02000`。
- 完整 App BIN 上限為 247 KiB，即 252,928 bytes，包含向量、metadata、padding 與 CRC32。
- 最後 `0x3FC00–0x3FFFF` 保留。
- Boot/App 的 MCU、介面、IRQ ABI、分區與 metadata 契約須相容。
- END/EOT 結果未知時保留報告並讀取狀態，不自動重複擦除或更新。

更新成功以 App 啟動及全部 installed metadata 確認，不能只由進度 100% 判斷。
冷啟動與故障恢復的證據範圍見[實板紀錄](https://released.github.io/slide_boot_loader_for_RL78/experiments.html#f24-uart-update-measurements)。

## 程式位置

- `custom_func.c`：`hardware_init()` 初始化與 `loop()` 前景服務。
- `hal/device`：板級初始化、UART、timer 與 CPU 交接。
- `hal/isp`：封包、狀態與資料傳輸。
- `hal/image`：metadata 與 CRC 驗證。
- `hal/flash`：選定更新角色的 Flash 服務。
- `tools`：專案內建置、metadata 與封裝檢查。

[封包格式](../PROTOCOL.md) · [工程與接線](https://released.github.io/slide_boot_loader_for_RL78/uart-device.html#upgrade-f24-uart)
