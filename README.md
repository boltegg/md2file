<p align="center">
  <img src="assets/icon.svg" alt="MD2File icon" width="96" height="96" />
</p>

<h1 align="center">MD2File</h1>

<p align="center">
  <strong>Вставте форматований текст або Markdown — скопіюйте в буфер обміну як справжній <code>.md</code> файл.</strong><br/>
  Легкий офлайн-редактор для macOS, Windows та Linux без Electron і зайвих залежностей.
</p>

<p align="center">
  <a href="https://github.com/boltegg/md2file/releases/latest">
    <img src="https://img.shields.io/github/v/release/boltegg/md2file?style=flat-square&color=2563eb&label=Release" alt="Latest release" />
  </a>
  <img src="https://img.shields.io/badge/macOS-Universal%20(arm64%20%2B%20x86__64)-111318?style=flat-square&logo=apple&logoColor=white" alt="macOS Universal" />
  <img src="https://img.shields.io/badge/Windows-x64%20%7C%20ARM64-0078D4?style=flat-square&logo=windows&logoColor=white" alt="Windows" />
  <img src="https://img.shields.io/badge/Linux-x64%20(.deb%20%7C%20.tar.gz)-E95420?style=flat-square&logo=linux&logoColor=white" alt="Linux" />
  <a href="LICENSE">
    <img src="https://img.shields.io/github/license/boltegg/md2file?style=flat-square&color=16a34a" alt="MIT License" />
  </a>
</p>

<p align="center">
  <a href="#завантаження">Завантаження</a> •
  <a href="#можливості">Можливості</a> •
  <a href="#гарячі-клавіші">Гарячі клавіші</a> •
  <a href="#збірка-з-вихідного-коду">Збірка</a> •
  <a href="CHANGELOG.md">Changelog</a>
</p>

<p align="center">
  <img src="assets/preview.svg" alt="MD2File Preview" width="880" />
</p>

---

## Навіщо це потрібно?

Часто хочеться швидко переслати відповідь з AI-чату, нотатку або шматок документації саме як **`.md` файл** у Telegram, Slack, Discord, пошту чи Finder — без збереження на диск і ручного пошуку файлу.

Звичайні веб-редактори у браузері не можуть покласти файл у системний буфер обміну через обмеження безпеки браузерів. **MD2File** використовує нативний системний WebView і прямий буфер обміну кожної ОС:
- **macOS** — `NSPasteboard` (`public.file-url`)
- **Windows** — Win32 `CF_HDROP` (`Clipboard.SetFileDropList`)
- **Linux** — GTK3 `x-special/gnome-copied-files` + `text/uri-list`

---

## Як це працює

1. **Скопіюйте** текст із чату (Antigravity, ChatGPT, Claude, Notion, Google Docs, браузера) або звичайний Markdown.
2. **Вставте** в MD2File (`⌘V` / `Ctrl+V`) — форматування автоматично збережеться у чистому Markdown, а назва файлу підтягнеться з першого `# Заголовка`.
3. **Натисніть «Скопіювати файлом»** (`⌘⇧C` / `Ctrl+Shift+C`) → натисніть `⌘V` / `Ctrl+V` у будь-якому месенджері, пошті чи файловому менеджері — вставиться готовий `.md` файл.

---

## Можливості

| Функція | Опис |
| --- | --- |
| **Копіювання файлом в 1 клік** | Кладе реальний UTF-8 `.md` файл у системний буфер обміну (`⌘⇧C` / `Ctrl+Shift+C`). |
| **Вставка з форматуванням (HTML / RTF → MD)** | Зберігає заголовки, **жирний**, *курсив*, ~~закреслений~~, списки, чеклісти, блоки коду, цитати, таблиці та посилання. Сирий Markdown із редакторів коду залишається без змін. |
| **Автоназва файлу** | Автоматично генерує охайну назву з першого `# Заголовка` (з підтримкою кирилиці) або дозволяє задати власну. |
| **Живий офлайн-перегляд** | Режими *Редактор* / *Разом* / *Перегляд*, автоматична світла й темна тема системи, працює без інтернету. |
| **Файли та чернетки** | Відкриття (`⌘O`), збереження (`⌘S`), Drag & Drop `.md` файлів, автозбереження чернетки та лічильник слів / символів / розміру. |
| **Ультралегка вага** | Нативний macOS `.app` важить ~330 КБ, Linux-пакет — ~22 КБ (без бандлу Chromium). |

---

## Завантаження

Завантажте актуальну збірку зі сторінки [**Releases**](https://github.com/boltegg/md2file/releases/latest):

| Платформа | Архітектура | Архів / Пакет | Системні вимоги |
| --- | --- | --- | --- |
| **macOS** | Universal (`arm64` + `x86_64`) | [`MD2File-1.2-macos-universal.zip`](https://github.com/boltegg/md2file/releases/download/v1.2/MD2File-1.2-macos-universal.zip) | macOS 13+ |
| **Windows** | `x64` | [`MD2File-1.2-windows-x64.zip`](https://github.com/boltegg/md2file/releases/download/v1.2/MD2File-1.2-windows-x64.zip) | Windows 10/11 (WebView2) |
| **Windows** | `ARM64` | [`MD2File-1.2-windows-arm64.zip`](https://github.com/boltegg/md2file/releases/download/v1.2/MD2File-1.2-windows-arm64.zip) | Windows 11 ARM64 |
| **Linux** | `x64` (Debian / Ubuntu) | [`MD2File-1.2-linux-amd64.deb`](https://github.com/boltegg/md2file/releases/download/v1.2/MD2File-1.2-linux-amd64.deb) | GTK 3 + WebKit2GTK 4.1 |
| **Linux** | `x64` (Portable) | [`MD2File-1.2-linux-x64.tar.gz`](https://github.com/boltegg/md2file/releases/download/v1.2/MD2File-1.2-linux-x64.tar.gz) | GTK 3 + WebKit2GTK 4.1 |

<details>
<summary><strong>Інструкції встановлення для macOS, Windows та Linux</strong></summary>

#### macOS
1. Розпакуйте `MD2File-1.2-macos-universal.zip` і перемістіть `MD2File.app` у `/Applications`.
2. Оскільки додаток має ad-hoc підпис, при першому запуску відкрийте через **Правий клік → Відкрити** або виконайте:
   ```zsh
   xattr -cr /Applications/MD2File.app
   ```

#### Windows
1. Розпакуйте `MD2File-1.2-windows-x64.zip` (або `windows-arm64.zip`).
2. Запустіть `MD2File.exe` — .NET вже вбудований у файл, а Microsoft Edge WebView2 є в системі Windows 10/11.

#### Linux
```bash
# Ubuntu / Debian (.deb)
sudo apt install ./MD2File-1.2-linux-amd64.deb
md2file

# Або портативний архів
tar -xzf MD2File-1.2-linux-x64.tar.gz
./md2file/md2file
```

</details>

---

## Гарячі клавіші

| Дія | macOS | Windows / Linux |
| --- | :---: | :---: |
| Скопіювати файлом (`.md`) | `⌘⇧C` | `Ctrl+Shift+C` |
| Вставити (зі збереженням форматування) | `⌘V` | `Ctrl+V` |
| Вставити без форматування | `⌘⇧V` | `Ctrl+Shift+V` |
| Зберегти файл як… | `⌘S` | `Ctrl+S` |
| Відкрити файл… | `⌘O` | `Ctrl+O` |
| Скасувати | `⌘Z` | `Ctrl+Z` |

---

## Архітектура

Усі платформи використовують **єдиний спільний інтерфейс** ([`src/index.html`](src/index.html)) і тонку нативну оболонку для роботи з файлами та буфером обміну:

```text
md2file/
├── src/
│   ├── index.html              # Спільний UI редактора, Markdown-рендерер і конвертер HTML → MD
│   └── main.swift              # macOS (AppKit + WKWebView + NSPasteboard)
├── platforms/
│   ├── windows/                # Windows (.NET 8 WinForms + WebView2 + CF_HDROP)
│   └── linux/                  # Linux (C + GTK3 + WebKit2GTK + text/uri-list)
├── scripts/
│   └── make_icon.swift         # Генератор іконки AppIcon.icns для macOS
├── assets/                     # SVG-іконка та прев’ю для README
├── build.sh                    # Локальна збірка macOS Universal (.app)
└── .github/workflows/
    └── release.yml             # CI/CD-збірка всіх платформ при пуші тегу v*
```

---

## Збірка з вихідного коду

<details>
<summary><strong>Показати команди збірки</strong></summary>

#### macOS (Xcode Command Line Tools)
```zsh
./build.sh             # Universal (arm64 + x86_64)
./build.sh native      # Лише поточна архітектура
```

#### Windows (.NET 8 SDK)
```powershell
dotnet publish platforms/windows/MD2File.csproj -c Release -r win-x64 --self-contained true -o dist-win
```

#### Linux (Ubuntu / Debian)
```bash
sudo apt install gcc pkg-config libgtk-3-dev libwebkit2gtk-4.1-dev libjson-glib-dev
./platforms/linux/build-linux.sh
```

</details>

---

## Ліцензія

Поширюється за ліцензією [MIT](LICENSE).
