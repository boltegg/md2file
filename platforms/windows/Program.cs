using System.Collections.Specialized;
using System.Diagnostics;
using System.Reflection;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace MD2File;

internal static class Program
{
    [STAThread]
    private static void Main(string[] args)
    {
        ApplicationConfiguration.Initialize();
        string? initialFile = args.Length > 0 && File.Exists(args[0]) ? args[0] : null;
        Application.Run(new MainForm(initialFile));
    }
}

internal sealed class MainForm : Form
{
    private readonly WebView2 _webView;
    private readonly string _stagingRoot;
    private readonly string? _initialFile;
    private bool _initialFileLoaded;

    public MainForm(string? initialFile)
    {
        _initialFile = initialFile;
        _stagingRoot = Path.Combine(Path.GetTempPath(), "MD2FileClipboard");
        Directory.CreateDirectory(_stagingRoot);

        Text = "MD2File";
        Width = 1080;
        Height = 720;
        MinimumSize = new Size(680, 460);
        StartPosition = FormStartPosition.CenterScreen;

        _webView = new WebView2 { Dock = DockStyle.Fill };
        Controls.Add(_webView);

        Load += async (_, _) => await InitializeWebViewAsync();
    }

    private async Task InitializeWebViewAsync()
    {
        try
        {
            string appData = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "MD2File"
            );
            string userDataDir = Path.Combine(appData, "WebView2");
            string uiDir = Path.Combine(appData, "ui");
            Directory.CreateDirectory(userDataDir);
            Directory.CreateDirectory(uiDir);

            // Extract embedded index.html so virtual host provides persistent localStorage
            string html = LoadEmbeddedHtml();
            await File.WriteAllTextAsync(Path.Combine(uiDir, "index.html"), html, new UTF8Encoding(false));

            var env = await CoreWebView2Environment.CreateAsync(null, userDataDir);
            await _webView.EnsureCoreWebView2Async(env);

            _webView.CoreWebView2.Settings.IsStatusBarEnabled = false;
            _webView.CoreWebView2.Settings.AreDefaultContextMenusEnabled = true;
            _webView.CoreWebView2.SetVirtualHostNameToFolderMapping(
                "md2file.local",
                uiDir,
                CoreWebView2HostResourceAccessKind.Allow
            );

            _webView.CoreWebView2.WebMessageReceived += OnWebMessageReceived;
            _webView.CoreWebView2.NavigationStarting += OnNavigationStarting;
            _webView.CoreWebView2.NavigationCompleted += OnNavigationCompleted;

            _webView.CoreWebView2.Navigate("https://md2file.local/index.html");
        }
        catch (Exception ex)
        {
            MessageBox.Show(
                $"Не вдалося ініціалізувати WebView2. Переконайтеся, що встановлено Microsoft Edge WebView2 Runtime.\n\n{ex.Message}",
                "MD2File",
                MessageBoxButtons.OK,
                MessageBoxIcon.Error
            );
        }
    }

    private static string LoadEmbeddedHtml()
    {
        var asm = Assembly.GetExecutingAssembly();
        using var stream = asm.GetManifestResourceStream("MD2File.index.html")
            ?? throw new FileNotFoundException("Embedded MD2File.index.html not found.");
        using var reader = new StreamReader(stream, Encoding.UTF8);
        return reader.ReadToEnd();
    }

    private void OnNavigationStarting(object? sender, CoreWebView2NavigationStartingEventArgs e)
    {
        if (string.IsNullOrEmpty(e.Uri)) return;
        if (e.Uri.StartsWith("https://md2file.local/", StringComparison.OrdinalIgnoreCase)) return;

        if (e.Uri.StartsWith("http://", StringComparison.OrdinalIgnoreCase) ||
            e.Uri.StartsWith("https://", StringComparison.OrdinalIgnoreCase) ||
            e.Uri.StartsWith("mailto:", StringComparison.OrdinalIgnoreCase))
        {
            e.Cancel = true;
            try
            {
                Process.Start(new ProcessStartInfo(e.Uri) { UseShellExecute = true });
            }
            catch { }
        }
    }

    private void OnNavigationCompleted(object? sender, CoreWebView2NavigationCompletedEventArgs e)
    {
        if (!_initialFileLoaded && !string.IsNullOrEmpty(_initialFile) && File.Exists(_initialFile))
        {
            _initialFileLoaded = true;
            OpenFileIntoEditor(_initialFile);
        }
    }

    private void OnWebMessageReceived(object? sender, CoreWebView2WebMessageReceivedEventArgs e)
    {
        try
        {
            using var doc = JsonDocument.Parse(e.WebMessageAsJson);
            var root = doc.RootElement;
            if (!root.TryGetProperty("action", out var actionProp)) return;
            string action = actionProp.GetString() ?? "";

            switch (action)
            {
                case "copyAsFile":
                {
                    string content = root.TryGetProperty("content", out var c) ? c.GetString() ?? "" : "";
                    string filename = root.TryGetProperty("filename", out var f) ? f.GetString() ?? "document.md" : "document.md";
                    HandleCopyAsFile(content, filename);
                    break;
                }
                case "saveFile":
                {
                    string content = root.TryGetProperty("content", out var c) ? c.GetString() ?? "" : "";
                    string filename = root.TryGetProperty("filename", out var f) ? f.GetString() ?? "document.md" : "document.md";
                    HandleSaveFile(content, filename);
                    break;
                }
                case "openFile":
                {
                    HandleOpenFile();
                    break;
                }
                case "pasteText":
                {
                    var (text, html) = ReadClipboard();
                    SendToJs("pastedText", new { text, html });
                    break;
                }
                case "pastePlain":
                {
                    var (text, _) = ReadClipboard();
                    SendToJs("nativePaste", new { text, html = "", plainOnly = true });
                    break;
                }
                case "copyText":
                {
                    string content = root.TryGetProperty("content", out var c) ? c.GetString() ?? "" : "";
                    Clipboard.SetText(content, TextDataFormat.UnicodeText);
                    SendToJs("copyTextResult", new { ok = true });
                    break;
                }
            }
        }
        catch (Exception ex)
        {
            SendToJs("copyAsFileResult", new { ok = false, error = ex.Message });
        }
    }

    private static string SanitizeFilename(string raw)
    {
        string name = (raw ?? "").Trim();
        if (string.IsNullOrEmpty(name)) name = "document.md";

        char[] invalid = Path.GetInvalidFileNameChars();
        var sb = new StringBuilder(name.Length);
        foreach (char ch in name)
        {
            sb.Append(Array.IndexOf(invalid, ch) >= 0 || ch == '/' || ch == '\\' || ch == ':' ? '-' : ch);
        }
        name = Regex.Replace(sb.ToString(), @"\s{2,}", " ").Trim(' ', '.');
        if (string.IsNullOrEmpty(name)) name = "document";

        if (!name.EndsWith(".md", StringComparison.OrdinalIgnoreCase) &&
            !name.EndsWith(".markdown", StringComparison.OrdinalIgnoreCase))
        {
            name += ".md";
        }
        return name;
    }

    private void HandleCopyAsFile(string content, string rawFilename)
    {
        try
        {
            string filename = SanitizeFilename(rawFilename);
            Directory.CreateDirectory(_stagingRoot);
            string batchDir = Path.Combine(_stagingRoot, Guid.NewGuid().ToString("N")[..8]);
            Directory.CreateDirectory(batchDir);

            string filePath = Path.Combine(batchDir, filename);
            File.WriteAllText(filePath, content, new UTF8Encoding(false));

            var files = new StringCollection { filePath };
            Clipboard.SetFileDropList(files);

            PruneOldCopies(20);
            SendToJs("copyAsFileResult", new { ok = true, filename, path = filePath });
        }
        catch (Exception ex)
        {
            SendToJs("copyAsFileResult", new { ok = false, error = ex.Message });
        }
    }

    private void HandleSaveFile(string content, string rawFilename)
    {
        using var dialog = new SaveFileDialog
        {
            Title = "Зберегти Markdown файл",
            FileName = SanitizeFilename(rawFilename),
            Filter = "Markdown (*.md)|*.md|Усі файли (*.*)|*.*",
            DefaultExt = "md",
            AddExtension = true
        };

        if (dialog.ShowDialog(this) == DialogResult.OK)
        {
            try
            {
                File.WriteAllText(dialog.FileName, content, new UTF8Encoding(false));
                SendToJs("saveFileResult", new { ok = true, filename = Path.GetFileName(dialog.FileName) });
            }
            catch (Exception ex)
            {
                SendToJs("saveFileResult", new { ok = false, error = ex.Message });
            }
        }
    }

    private void HandleOpenFile()
    {
        using var dialog = new OpenFileDialog
        {
            Title = "Відкрити Markdown файл",
            Filter = "Markdown (*.md;*.markdown;*.txt)|*.md;*.markdown;*.txt|Усі файли (*.*)|*.*",
            Multiselect = false
        };

        if (dialog.ShowDialog(this) == DialogResult.OK)
        {
            OpenFileIntoEditor(dialog.FileName);
        }
    }

    private void OpenFileIntoEditor(string path)
    {
        try
        {
            string content = File.ReadAllText(path, Encoding.UTF8);
            SendToJs("loadFile", new { filename = Path.GetFileName(path), content });
        }
        catch { }
    }

    private static (string text, string html) ReadClipboard()
    {
        string text = "";
        string html = "";
        try
        {
            if (Clipboard.ContainsText(TextDataFormat.UnicodeText))
                text = Clipboard.GetText(TextDataFormat.UnicodeText);
            else if (Clipboard.ContainsText(TextDataFormat.Text))
                text = Clipboard.GetText(TextDataFormat.Text);

            if (Clipboard.ContainsText(TextDataFormat.Html))
                html = ExtractCfHtml(Clipboard.GetText(TextDataFormat.Html));
        }
        catch { }
        return (text, html);
    }

    private static string ExtractCfHtml(string raw)
    {
        if (string.IsNullOrEmpty(raw)) return "";

        const string startMarker = "<!--StartFragment-->";
        const string endMarker = "<!--EndFragment-->";
        int sIdx = raw.IndexOf(startMarker, StringComparison.OrdinalIgnoreCase);
        int eIdx = raw.IndexOf(endMarker, StringComparison.OrdinalIgnoreCase);
        if (sIdx >= 0 && eIdx > sIdx)
        {
            return raw.Substring(sIdx + startMarker.Length, eIdx - (sIdx + startMarker.Length));
        }

        int htmlTag = raw.IndexOf("<html", StringComparison.OrdinalIgnoreCase);
        if (htmlTag >= 0) return raw.Substring(htmlTag);

        int firstTag = raw.IndexOf('<');
        return firstTag >= 0 ? raw.Substring(firstTag) : raw;
    }

    private void PruneOldCopies(int keepLast)
    {
        try
        {
            var dirs = new DirectoryInfo(_stagingRoot)
                .GetDirectories()
                .OrderByDescending(d => d.CreationTimeUtc)
                .Skip(keepLast);
            foreach (var d in dirs)
            {
                try { d.Delete(true); } catch { }
            }
        }
        catch { }
    }

    private void SendToJs(string eventName, object payload)
    {
        string json = JsonSerializer.Serialize(payload);
        string script = $"window.onNativeEvent && window.onNativeEvent({JsonSerializer.Serialize(eventName)}, {json});";
        if (InvokeRequired)
        {
            BeginInvoke(() => _webView.CoreWebView2?.ExecuteScriptAsync(script));
        }
        else
        {
            _webView.CoreWebView2?.ExecuteScriptAsync(script);
        }
    }
}
