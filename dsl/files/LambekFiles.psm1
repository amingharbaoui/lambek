#Requires -Version 7.2
# Where Lambek looks for files when no folder is said ("find my CV", "list the large files"): in every folder the
# user let it work in, through the index of each one, brought up to date first (only the folders that changed since
# are read again). The files come back as the disk has them now, so their size and date are those of today

Set-StrictMode -Version Latest

function Get-LambekIndexedFile {
    # The files of the folders the user let Lambek work in. A folder that cannot be read is said as an error of its
    # own, so the answer can say which ones were left out. With no folder given yet, nothing is guessed: it says so
    [CmdletBinding()]
    param(
        # Lambek's data folder: the folders given (access.json) and their indexes
        [Parameter(Mandatory)]
        [string] $Data
    )

    # (tests and benchmarks, where every folder is open: the folder Lambek runs in, as before)
    if ($env:LAMBEK_ACCESS -eq 'open') {
        Get-ChildItem -File -Recurse
        return
    }

    $access = Join-Path $Data 'access.json'
    $folders = @()
    if (Test-Path -LiteralPath $access -PathType Leaf) {
        $folders = @(Get-Content -LiteralPath $access -Raw | ConvertFrom-Json | ForEach-Object { $_.Path } | Where-Object { $_ })
    }
    # (thrown as an error that stops the step, which a silenced error would not be)
    if ($folders.Count -eq 0) {
        $PSCmdlet.ThrowTerminatingError([Management.Automation.ErrorRecord]::new([InvalidOperationException]::new('Lambek has no folder to look in yet. Say which folder: it asks for it first.'), 'NoFolder', 'PermissionDenied', $Data))
    }

    foreach ($folder in $folders) {
        # (a folder given that is gone since holds nothing)
        if (-not (Test-Path -LiteralPath $folder -PathType Container)) { continue }
        $key = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($folder.ToLowerInvariant()))).Substring(0, 16)
        $index = [LambekFileIndex]::Refresh($folder, (Join-Path $Data "index/$key.txt"))
        foreach ($unread in $index.Unread) {
            Write-Error -Message "Access to the path '$unread' is denied." -Category PermissionDenied -TargetObject $unread
        }
        foreach ($path in $index.Files) {
            $file = [IO.FileInfo]::new($path)
            # (gone since the folder was read: never said to be there)
            if ($file.Exists) { $file }
        }
    }
}

Export-ModuleMember -Function Get-LambekIndexedFile
