# RL78_F24_ISP_Boot_loader_UART_app

[繁體中文](README.zh-TW.md) | [English](README.md)

UART ISP Application，提供執行狀態與返回 Boot 的控制流程。

## 硬體與建置

| 項目 | 設定 |
| --- | --- |
| MCU | RL78/F24，R7F124FPJ5xFB |
| 時脈 | X1 4 MHz，CPU 40 MHz |
| 資料 UART1 | TX P74／RX P75，115200，8-N-1 |
| 診斷 UART0 | TX P15／RX P16，115200，8-N-1 |
| 本專案交付檔 | `DefaultBuild/RL78_F24_ISP_Boot_loader_UART_app_update.bin` |

以 CS+ IDE 開啟 `RL78_F24_ISP_Boot_loader_UART_app.mtpj` 並執行 Build／Rebuild。
周邊設定變更後先在同名 `.scfg` Generate Code，再 Rebuild。
本專案持有獨立來源碼與工具。

## 操作

1. 以燒錄器安裝 Boot 專案的 `DefaultBuild/boot0000_1FFF.hex`。
2. 離開 Debug 並拔除 E2 Lite，以 standalone 執行。
3. 完成 Tool 的 **Open + Probe Host**，選擇 **UART / Xmodem → UART ISP**。
4. 載入 App 專案的 `DefaultBuild/RL78_F24_ISP_Boot_loader_UART_app_update.bin`。
5. 執行 **Discover Target**。目前為 App 時先執行 **Enter Boot**。
6. 執行 **Start Device Update**。完成條件為 END/EOT、App 啟動及全部 256 bytes installed metadata 一致。

## 映像與限制

- Boot 為 8 KiB，App 起點為 `0x02000`。
- 完整 App BIN 上限為 247 KiB，即 252,928 bytes，包含向量、metadata、padding 與 CRC32。
- 最後 `0x3FC00–0x3FFFF` 保留。
- Boot/App 的 MCU、介面、IRQ ABI、分區與 metadata 契約須相容。
- END/EOT 結果未知時保留報告並讀取狀態，不自動重複擦除或更新。

## 工程入口

- `custom_func.c`：`hardware_init()` 初始化與 `loop()` 前景服務。
- `hal/device`：板級初始化、UART、timer 與 CPU 交接。
- `hal/isp`：封包、狀態與資料傳輸。
- `hal/image`：metadata 與 CRC 驗證。
- `hal/flash`：選定更新角色的 Flash 服務。
- `tools`：專案內建置、metadata 與封裝檢查。

[完整指南 Markdown](docs/PROJECT_GUIDE.md) · [HTML](docs/PROJECT_GUIDE.html) · [PDF](docs/PROJECT_GUIDE.pdf)

[Tool 操作](https://released.github.io/slide_simple_renesas_isp_tool/uart.html) · [工程與接線](https://released.github.io/slide_boot_loader_for_RL78/uart-device.html#upgrade-f24-uart) · [封包格式](PROTOCOL.md)

## ????

[Transfer](https://github.com/released/RL78_F24_UART_Transfer) ? [Boot](https://github.com/released/RL78_F24_ISP_Boot_loader_UART) ? [App](https://github.com/released/RL78_F24_ISP_Boot_loader_UART_app)
