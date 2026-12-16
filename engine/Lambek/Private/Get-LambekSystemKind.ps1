function Get-LambekSystemKind {
    # The kind of every file extension the machine knows: image, video, audio, text, document, compressed
    $kinds = @{}

    # Windows: the PerceivedType of each extension in the registry
    if ($IsWindows) {
        try {
            $root = [Microsoft.Win32.Registry]::ClassesRoot
            foreach ($name in $root.GetSubKeyNames()) {
                if (-not $name.StartsWith('.')) { continue }
                $key = $root.OpenSubKey($name)
                if (-not $key) { continue }
                $kind = $key.GetValue('PerceivedType')
                $key.Dispose()
                if ($kind) { Add-LambekKindExtension -Kinds $kinds -Kind ([string] $kind).ToLowerInvariant() -Extension $name }
            }
        }
        catch {
            Write-Verbose "The registry could not be read: $($_.Exception.Message)"
        }
    }

    # Linux and macOS: the media types of mime.types
    foreach ($path in '/etc/mime.types', '/usr/share/mime/mime.types') {
        if ($IsWindows -or -not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        foreach ($line in [IO.File]::ReadLines($path)) {
            if ($line -notmatch '^(?<type>[a-z]+/\S+)\s+(?<ext>.+)$') { continue }
            $extensions = $Matches['ext'] -split '\s+'
            $kind = switch -Regex ($Matches['type']) {
                '^image/' { 'image'; break }
                '^video/' { 'video'; break }
                '^audio/' { 'audio'; break }
                '^text/' { 'text'; break }
                '^application/.*(zip|compress|x-tar|rar|7z|bzip|x-xz|lzma|zstd)' { 'compressed'; break }
                '^application/.*(pdf|msword|officedocument|opendocument|rtf|ms-excel|ms-powerpoint|epub)' { 'document'; break }
            }
            if (-not $kind) { continue }
            foreach ($extension in $extensions) { Add-LambekKindExtension -Kinds $kinds -Kind $kind -Extension ".$extension" }
        }
        break
    }

    $sorted = @{}
    foreach ($kind in $kinds.Keys) { $sorted[$kind] = [string[]] @($kinds[$kind] | Sort-Object -Unique) }
    return $sorted
}
