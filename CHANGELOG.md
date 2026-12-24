# Changelog

Усі помітні зміни в проєкті **MD2File**.

## [v1.2](https://github.com/boltegg/md2file/releases/tag/v1.2) — 2026-12-24
### Додано
- **macOS Universal (`arm64` + `x86_64`)** — єдиний `.app` для Apple Silicon та Intel Mac.
- **Windows (`x64` і `ARM64`)** — нативна оболонка на .NET 8 WinForms + WebView2 із системним `CF_HDROP` буфером обміну та підтримкою `CF_HTML`.
- **Linux (`x64`)** — нативна оболонка на C + GTK3 + WebKit2GTK (`.deb` і `.tar.gz`) із підтримкою `x-special/gnome-copied-files` та `text/uri-list`.
- Адаптивні підказки гарячих клавіш (`⌘` на macOS, `Ctrl+` на Windows / Linux).
- Автоматична мультиплатформна CI/CD-збірка через GitHub Actions.
- Документація в `README.md`.

## [v1.1](https://github.com/boltegg/md2file/releases/tag/v1.1) — 2026-12-24
### Додано
- Автоматична конвертація форматованого тексту з буфера обміну (**HTML / RTF → Markdown**) при вставці з чатів, браузера, Notion, Google Docs та Apple Notes.
- Команда **«Вставити без форматування»** (`⌘⇧V`) у меню «Редагування».
- Збереження сирого Markdown без змін при копіюванні з редакторів коду (VS Code тощо).

## [v1.0](https://github.com/boltegg/md2file/releases/tag/v1.0) — 2026-12-24
### Додано
- Перший нативний реліз для macOS (`arm64`) на базі AppKit + `WKWebView`.
- Копіювання `.md` файлу в системний буфер обміну (`NSPasteboard`) в один клік (`⌘⇧C`).
- Живий офлайн-перегляд Markdown (режими *Редактор* / *Разом* / *Перегляд*), автоназва файлу з першого `# Заголовка`, Drag & Drop, збереження та відкриття файлів.
