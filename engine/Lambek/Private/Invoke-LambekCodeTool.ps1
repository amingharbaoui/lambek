function Invoke-LambekCodeTool {
    param(
        [string] $FilePath,
        [string[]] $ArgumentList = @(),
        [string] $InputText,
        [int] $TimeoutSeconds = 60
    )

    # A child process with its own pipes: each argument is passed as it is, never through a shell
    $start = [System.Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $FilePath
    foreach ($argument in $ArgumentList) { $start.ArgumentList.Add($argument) }
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.StandardInputEncoding = [System.Text.UTF8Encoding]::new($false)
    $start.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $start.StandardErrorEncoding = [System.Text.Encoding]::UTF8

    $process = [System.Diagnostics.Process]::new()
    $process.StartInfo = $start
    $timedOut = $false
    try {
        [void] $process.Start()
        # Both outputs are read while the program runs, so a long message never blocks it
        $output = $process.StandardOutput.ReadToEndAsync()
        $failure = $process.StandardError.ReadToEndAsync()
        try {
            if ($InputText) { $process.StandardInput.Write($InputText) }
            $process.StandardInput.Close()
        }
        catch { Write-Verbose "The tool closed its input early: $($_.Exception.Message)" }

        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            $timedOut = $true
            try { $process.Kill($true) } catch { Write-Verbose "The tool could not be stopped: $($_.Exception.Message)" }
            return [pscustomobject]@{ ExitCode = -1; Output = ''; Error = "stopped after $TimeoutSeconds seconds"; TimedOut = $true }
        }
        $process.WaitForExit()
        return [pscustomobject]@{ ExitCode = $process.ExitCode; Output = $output.GetAwaiter().GetResult(); Error = $failure.GetAwaiter().GetResult(); TimedOut = $timedOut }
    }
    catch {
        return [pscustomobject]@{ ExitCode = -1; Output = ''; Error = $_.Exception.Message; TimedOut = $false }
    }
    finally {
        $process.Dispose()
    }
}
