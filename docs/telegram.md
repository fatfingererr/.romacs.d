# Romacs 裡的 Telegram

`M-x my/telegram` 在 Romacs 終端機開啟 [RTG](https://github.com/bercly0b/rtg)。第一次啟動時，在終端機輸入手機號碼、Telegram 驗證碼，以及兩步驟驗證密碼（如有啟用）。

在聊天列表按 `/` 搜尋「已儲存的訊息」（Saved Messages）。進入聊天後按 `A` 選檔，按 `?` 看完整快捷鍵。

Windows x64 的 RTG 放在 `bin/rtg/rtg.exe`，更新時可從 [RTG Releases](https://github.com/bercly0b/rtg/releases) 取得。Romacs 也可以使用 PATH 上的 `rtg`。

## 在 RTG 和 Romacs 之間切換

- 按 Ctrl 或 Alt 組合鍵時，Telegram 終端會先進入 Romacs 自由模式，並照常執行該快捷鍵，例如 `M-m` 或 `C-x o`。按 `C-c C-j` 回到 RTG 輸入模式。
- 若要把一組快捷鍵送給 RTG，先按 `C-q`，例如 `C-q C-g`。

Telegram 終端沿用 Romacs 的背景，並使用淺色訊息和較亮的時間等次要文字。

## 下載和上傳附件

先用 `C-c C-j` 回到 RTG 輸入模式（如果分窗顯示 `:free`）。

- 在聊天內用 `j`／`k` 選中有 `[Document]` 的訊息。按大寫 `S` 存到 Downloads，按大寫 `D` 下載到 RTG 快取，按小寫 `l` 開啟該附件。
- 上傳時，先進入目標聊天（例如「已儲存的訊息」），再按大寫 `A` 開啟選檔器，選擇檔案並依畫面提示送出。
