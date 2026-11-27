using System.Diagnostics;
using System.Text;

namespace QLChiTieuNhom.Api.Services;

/// <summary>
/// Cập nhật bản web đang chia sẻ từ mã nguồn mới nhất trên máy chủ:
///   - "web"    : flutter build web rồi chép build/web vào wwwroot (giữ thư mục uploads).
///   - "backend": thử biên dịch backend; nếu được thì dừng server để chia_se_web.bat chạy lại bản mới,
///                sau đó dựng lại cả bản web.
/// Mỗi lúc chỉ chạy một lần cập nhật. Lệnh chạy cố định, không nhận tham số từ người dùng.
/// </summary>
public class WebUpdateService(IWebHostEnvironment env, IHostApplicationLifetime lifetime, ILogger<WebUpdateService> logger)
{
    private readonly object _lock = new();
    private readonly StringBuilder _log = new();

    public bool Running { get; private set; }
    public string Step { get; private set; } = "";
    public bool? Success { get; private set; }
    public string Message { get; private set; } = "";
    public DateTime? StartedAt { get; private set; }
    public DateTime? FinishedAt { get; private set; }

    /// <summary>Server được chạy bởi vòng lặp trong chia_se_web.bat nên tự bật lại khi dừng.</summary>
    public bool CanRestart => Environment.GetEnvironmentVariable("QLCT_AUTO_RESTART") == "1";

    /// <summary>Thư mục gốc dự án Flutter (chứa pubspec.yaml).</summary>
    private string ProjectRoot => Path.GetFullPath(Path.Combine(env.ContentRootPath, "..", ".."));
    private string WebRoot => env.WebRootPath ?? Path.Combine(env.ContentRootPath, "wwwroot");

    public object Status()
    {
        lock (_lock)
        {
            var log = _log.ToString();
            return new
            {
                running = Running, step = Step, success = Success, message = Message,
                startedAt = StartedAt, finishedAt = FinishedAt, canRestart = CanRestart,
                webVersion = WebVersion(),
                log = log.Length > 4000 ? log[^4000..] : log,
            };
        }
    }

    private string? WebVersion()
    {
        var f = Path.Combine(WebRoot, "index.html");
        return File.Exists(f) ? File.GetLastWriteTime(f).ToString("dd/MM/yyyy HH:mm:ss") : null;
    }

    /// <summary>Bắt đầu cập nhật chạy nền. Trả về thông báo lỗi nếu không bắt đầu được.</summary>
    public string? Start(string mode)
    {
        if (mode != "web" && mode != "backend") return "Kiểu cập nhật không hợp lệ";
        if (mode == "backend" && !CanRestart)
            return "Server không được chạy bằng chia_se_web.bat nên không tự khởi động lại được";
        if (!File.Exists(Path.Combine(ProjectRoot, "pubspec.yaml")))
            return "Không tìm thấy mã nguồn Flutter ở " + ProjectRoot;
        lock (_lock)
        {
            if (Running) return "Đang có một lần cập nhật chạy, hãy đợi";
            Running = true; Success = null; Message = ""; Step = "Chuẩn bị"; _log.Clear();
            StartedAt = DateTime.Now; FinishedAt = null;
        }
        _ = Task.Run(() => RunAsync(mode));
        return null;
    }

    private async Task RunAsync(string mode)
    {
        var restart = false;
        try
        {
            if (mode == "backend")
            {
                SetStep("Kiểm tra mã backend biên dịch được");
                var outDir = Path.Combine(Path.GetTempPath(), "qlct_build_check");
                await RunAsync("dotnet", $"build \"{env.ContentRootPath}\" -o \"{outDir}\" --nologo -v q");
            }
            SetStep("Dựng bản web (flutter build web)");
            await RunAsync("cmd.exe", "/c flutter build web --release --no-wasm-dry-run");
            SetStep("Chép bản web vào wwwroot");
            CopyWeb(Path.Combine(ProjectRoot, "build", "web"), WebRoot);
            restart = mode == "backend";
            Finish(true, restart ? "Đã dựng xong, server đang khởi động lại" : "Đã cập nhật bản web");
        }
        catch (Exception ex)
        {
            logger.LogWarning(ex, "Cập nhật thất bại");
            Finish(false, ex.Message);
        }
        if (restart)
        {
            await Task.Delay(3000); // cho app kịp đọc trạng thái "thành công"
            lifetime.StopApplication();
        }
    }

    private void SetStep(string s) { lock (_lock) { Step = s; _log.AppendLine("== " + s); } }

    private void Finish(bool ok, string msg)
    {
        lock (_lock) { Running = false; Success = ok; Message = msg; FinishedAt = DateTime.Now; Step = ""; _log.AppendLine(msg); }
    }

    private async Task RunAsync(string file, string args)
    {
        var psi = new ProcessStartInfo(file, args)
        {
            WorkingDirectory = ProjectRoot,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            UseShellExecute = false,
            CreateNoWindow = true,
            StandardOutputEncoding = Encoding.UTF8,
            StandardErrorEncoding = Encoding.UTF8,
        };
        using var p = new Process { StartInfo = psi };
        void Add(string? line) { if (line != null) lock (_lock) _log.AppendLine(line); }
        p.OutputDataReceived += (_, e) => Add(e.Data);
        p.ErrorDataReceived += (_, e) => Add(e.Data);
        p.Start();
        p.BeginOutputReadLine();
        p.BeginErrorReadLine();
        using var cts = new CancellationTokenSource(TimeSpan.FromMinutes(15));
        try { await p.WaitForExitAsync(cts.Token); }
        catch (OperationCanceledException) { p.Kill(true); throw new InvalidOperationException("Quá 15 phút, đã dừng"); }
        if (p.ExitCode != 0) throw new InvalidOperationException($"Lệnh \"{file} {args}\" lỗi (mã {p.ExitCode}), xem nhật ký");
    }

    /// <summary>Chép đè tệp web, không xóa gì trong wwwroot (ảnh uploads giữ nguyên).</summary>
    private static void CopyWeb(string from, string to)
    {
        if (!File.Exists(Path.Combine(from, "index.html"))) throw new InvalidOperationException("Không thấy build/web/index.html");
        foreach (var f in Directory.EnumerateFiles(from, "*", SearchOption.AllDirectories))
        {
            var rel = Path.GetRelativePath(from, f);
            if (rel.Equals("index.html", StringComparison.OrdinalIgnoreCase)) continue;
            var dest = Path.Combine(to, rel);
            Directory.CreateDirectory(Path.GetDirectoryName(dest)!);
            File.Copy(f, dest, true);
        }
        // index.html chép sau cùng để trình duyệt không tải trang mới khi tệp js chưa chép xong
        File.Copy(Path.Combine(from, "index.html"), Path.Combine(to, "index.html"), true);
    }
}
