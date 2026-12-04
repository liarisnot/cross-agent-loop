using System;
using System.Diagnostics;
using System.Text;

public static class Program
{
    public static int Main(string[] args)
    {
        string script = Environment.GetEnvironmentVariable("FAKE_AGY_SCRIPT");
        if (string.IsNullOrEmpty(script))
        {
            Console.Error.WriteLine("FAKE_AGY_SCRIPT is not set");
            return 2;
        }

        ProcessStartInfo psi = new ProcessStartInfo();
        psi.FileName = "pwsh";
        psi.UseShellExecute = false;
        psi.RedirectStandardOutput = true;
        psi.RedirectStandardError = true;
        psi.CreateNoWindow = true;
        psi.Arguments = BuildArguments(script, args);

        Process proc = Process.Start(psi);
        string stdout = "";
        string stderr = "";
        System.Threading.Thread outThread = new System.Threading.Thread(delegate()
        {
            stdout = proc.StandardOutput.ReadToEnd();
        });
        outThread.Start();
        stderr = proc.StandardError.ReadToEnd();
        proc.WaitForExit();
        outThread.Join();
        Console.Out.Write(stdout);
        Console.Error.Write(stderr);
        return proc.ExitCode;
    }

    static string BuildArguments(string script, string[] args)
    {
        StringBuilder sb = new StringBuilder();
        sb.Append("-NoProfile -File ");
        sb.Append(Quote(script));
        if (args != null)
        {
            for (int i = 0; i < args.Length; i++)
            {
                sb.Append(' ');
                sb.Append(Quote(args[i]));
            }
        }
        return sb.ToString();
    }

    static string Quote(string value)
    {
        if (value == null)
        {
            value = "";
        }
        StringBuilder sb = new StringBuilder();
        sb.Append('"');
        int slashes = 0;
        for (int i = 0; i < value.Length; i++)
        {
            char c = value[i];
            if (c == '\\')
            {
                slashes++;
                continue;
            }
            if (c == '"')
            {
                for (int j = 0; j < (slashes * 2) + 1; j++)
                {
                    sb.Append('\\');
                }
                sb.Append('"');
                slashes = 0;
                continue;
            }
            for (int j = 0; j < slashes; j++)
            {
                sb.Append('\\');
            }
            slashes = 0;
            sb.Append(c);
        }
        for (int j = 0; j < slashes * 2; j++)
        {
            sb.Append('\\');
        }
        sb.Append('"');
        return sb.ToString();
    }
}
