# MD2File

Легкий настільний Markdown-редактор із головною кнопкою **«Скопіювати файлом»** — вставляєте текст (або вже відформатовану відповідь із чату), натискаєте одну кнопку, і в системному буфері обміну з’являється справжній `.md` файл, готовий до `⌘V` / `Ctrl+V` у Telegram, Slack, Discord, Finder / Explorer, пошті чи браузері.

> Веб-редактори у браузері не можуть покласти справжній файл у системний буфер обміну через обмеження безпеки браузерів. **MD2File** використовує нативний системний WebView і системний буфер обміну кожної ОС (`NSPasteboard` на macOS, `CF_HDROP` на Windows, `text/uri-list` + `x-special/gnome-copied-files` на Linux).

---

## Можливості

- **Скопіювати файлом в один клік (`⌘⇧C` / `Ctrl+Shift+C`)** — кладе реальний `.md` файл у буфер обміну; одразу вставляється як вкладення у месенджери, пошту та файлові менеджери.
- **Розумна вставка з форматуванням (`⌘V` / `Ctrl+V`)** — при копіюванні вже відформатованого тексту з AI-чатів, браузера, Notion, Google Docs чи Apple Notes (HTML / RTF у буфері обміну) автоматично конвертує його у чистий Markdown (заголовки, **жирний**, *курсив*, списки, чеклісти, блоки коду, таблиці, цитати, посилання). Сирий Markdown із редакторів коду вставляється без змін.
- **Вставка без форматування (`⌘⇧V` / `Ctrl+Shift+V`)** — коли потрібен звичайний текст.
- **Автоназва файлу** — автоматично підставляє назву файлу з першого `# Заголовка` (можна змінити вручну в будь-який момент).
- **Живий офлайн-перегляд** — режими *Редактор* / *Разом* / *Перегляд*, автоматична світла і темна тема системи, працює повністю офлайн.
- **Відкрити / Зберегти / Drag & Drop** — стандартні системні діалоги, перетягування `.md` файлів у вікно, автозбереження чернетки та лічильник слів / символів / розміру файлу.

---

## Завантаження

Готові збірки доступні на сторінці [**Releases**](https://github.com/boltegg/md2file/releases/latest):

| Платформа | Архітектура | Файл | Вимоги |
| --- | --- | --- | --- |
| **macOS** | Universal (Apple Silicon + Intel) | `MD2File-<ver>-macos-universal.zip` | macOS 13+ |
| **Windows** | x64 / ARM64 | `MD2File-<ver>-windows-x64.zip` / `windows-arm64.zip` | Windows 10/11 (WebView2) |
| **Linux** | x64 (`.deb` / `.tar.gz`) | `MD2File-<ver>-linux-amd64.deb` / `linux-x64.tar.gz` | GTK 3 + WebKit2GTK 4.1 |

### Встановлення

#### macOS
1. Завантажте та розпакуйте `MD2File-<ver>-macos-universal.zip`.
2. Перемістіть `MD2File.app` у `/Applications`.
3. Оскільки додаток має ad-hoc підпис, при першому запуску відкрийте його через **Правий клік → Відкрити** або виконайте:
   ```zsh
   xattr -cr /Applications/MD2File.app
   ```

#### Windows
1. Завантажте та розпакуйте `MD2File-<ver>-windows-x64.zip` (або `windows-arm64.zip`).
2. Запустіть `MD2File.exe` (додатково встановлювати .NET не потрібно; WebView2 вже вбудований у Windows 10/11).

#### Linux (Ubuntu / Debian та інші)
- **Через `.deb`:**
  ```bash
  sudo apt install ./MD2File-<ver>-linux-amd64.deb
  md2file
  ```
- **Через портативний `.tar.gz`:**
  ```bash
  tar -xzf MD2File-<ver>-linux-x64.tar.gz
  ./md2file/md2file
  ```

---

## Гарячі клавіші

| Дія | macOS | Windows / Linux |
| --- | --- | --- |
| Скопіювати файлом (`.md`) | `⌘⇧C` | `Ctrl+Shift+C` |
| Вставити (зі збереженням форматування) | `⌘V` | `Ctrl+V` |
| Вставити без форматування | `⌘⇧V` | `Ctrl+Shift+V` |
| Зберегти файл як… | `⌘S` | `Ctrl+S` |
| Відкрити файл… | `⌘O` | `Ctrl+O` |
| Скасувати | `⌘Z` | `Ctrl+Z` |

---

## Структура проєкту

```text
.
├── src/
│   ├── index.html             # Спільний UI редактора, Markdown-рендерер і конвертер HTML → MD
│   └── main.swift             # Нативна оболонка для macOS (AppKit + WKWebView + NSPasteboard)
├── scripts/
│   └── make_icon.swift        # Генератор іконки AppIcon.icns для macOS
├── platforms/
│   ├── windows/               # Нативна оболонка для Windows (.NET 8 WinForms + WebView2)
│   └── linux/                 # Нативна оболонка для Linux (C + GTK3 + WebKit2GTK)
├── build.sh                   # Локальна збірка macOS Universal (.app)
└── .github/workflows/
    └── release.yml            # Автоматична збірка й публікація релізу для macOS, Windows і Linux
```

---

## Збірка з вихідного коду

### macOS
```zsh
./build.sh             # Universal (arm64 + x86_64)
./build.sh native      # Лише для поточної архітектури
```

### Windows (.NET 8 SDK)
```powershell
dotnet publish platforms/windows/MD2File.csproj -c Release -r win-x64 --self-contained true -o dist-win
```

### Linux (Ubuntu / Debian)
```bash
sudo apt install gcc pkg-config libgtk-3-dev libwebkit2gtk-4.1-dev libjson-glib-dev
./platforms/linux/build-linux.sh
```
