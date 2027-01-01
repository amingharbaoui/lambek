function Import-LambekUserPack {
    # The packs the user wrote: each folder of "packs" in the data folder, with its pack.json. Called when Lambek starts,
    # before each request and while the page of the packs is open: nothing is read again while no file has changed, and
    # a pack changed, added or taken away counts at once.
    # A pack may add to one that came with Lambek (the same types, other words and actions), or take its place: it then
    # has its name, and the first one is back when it goes. An exact copy counts only once it is changed. A pack that is
    # wrong is left out and says why; the others load
    [CmdletBinding()]
    param()

    $files = @(if (Test-Path -LiteralPath $script:UserPacks.Path -PathType Container) { Get-ChildItem -LiteralPath $script:UserPacks.Path -File -Recurse -Depth 2 })
    $stamp = @($files | Sort-Object FullName | ForEach-Object { "$($_.FullName)|$($_.Length)|$($_.LastWriteTimeUtc.Ticks)" }) -join "`n"
    if ($stamp -ceq $script:UserPacks.Stamp) { return }
    $script:UserPacks.Stamp = $stamp

    # Back to the packs that came with Lambek
    foreach ($entry in @($script:UserPacks.Found | Where-Object Loaded)) {
        if ($script:UserPacks.Replaced.ContainsKey($entry.Name)) { $null = Import-LambekPack -Path $script:UserPacks.Replaced[$entry.Name] }
        else { Clear-LambekMcpPack -Name $entry.Name }
    }
    Clear-LambekReadCache
    $script:UserPacks.Found = @()
    $script:UserPacks.Replaced = @{}
    if ($files.Count -eq 0) { return }

    $prints = @{}
    foreach ($pack in $script:Packs.Values) { if ($pack.Path -and (Test-Path -LiteralPath $pack.Path)) { $prints[(Get-LambekPackPrint -File $pack.Path)] = $pack.Name } }
    $mine = [System.Collections.Generic.HashSet[string]]::new()

    $found = foreach ($folder in Get-ChildItem -LiteralPath $script:UserPacks.Path -Directory | Sort-Object Name) {
        $file = Join-Path $folder.FullName 'pack.json'
        # (a folder with no file yet, or a file just made and still empty, is not a pack yet)
        if (-not (Test-Path -LiteralPath $file -PathType Leaf) -or (Get-Item -LiteralPath $file).Length -eq 0) { continue }
        $entry = [pscustomobject]@{ Name = $folder.Name; File = $file; Loaded = $false; Same = $null; Error = $null }
        try {
            $print = Get-LambekPackPrint -File $file
            if ($prints.ContainsKey($print)) { $entry.Same = $prints[$print]; $entry; continue }

            try { $data = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json -AsHashtable }
            catch { throw "This file is not valid JSON: $($_.Exception.Message)" }
            if ($data -isnot [hashtable] -or -not $data['Name']) { throw 'This file has no Name.' }

            $name = [string] $data.Name
            if ($mine.Contains($name)) { throw "Another of your packs is named '$name'." }
            $first = $(if ($script:Packs.Contains($name)) { $script:Packs[$name] })
            foreach ($action in @($data['Actions'] | Where-Object { $_ -and $_['Risk'] -eq 'low' })) {
                # (an action of the pack it replaces may do what it already did at that risk, and no more)
                $known = $(if ($first) { $first.Actions | Where-Object { $_.Id -eq $action['Id'] -and $_.Risk -eq 'low' } | Select-Object -First 1 })
                $already = @(if ($known) { Get-LambekChangingCommand -Action $known -Allowed $first.Commands })
                $change = @(Get-LambekChangingCommand -Action $action -Allowed @($data['Commands']) | Where-Object { $_ -notin $already })
                if ($change.Count -gt 0) { throw "The action '$($action['Id'])' cannot be low risk: $($change[0]) changes something." }
            }

            $null = Import-LambekPack -Path $file
            if ($first) { $script:UserPacks.Replaced[$name] = $first.Path }
            $entry.Name = $name
            $entry.Loaded = $true
            $prints[$print] = $name
            $null = $mine.Add($name)
        }
        catch { $entry.Error = $_.Exception.Message }
        $entry
    }
    $script:UserPacks.Found = @($found)
}

function Get-LambekPackPrint {
    # What a pack is made of: the names and the texts of all the files of its folder, so only an exact copy has the same
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string] $File
    )

    $folder = Split-Path -Path $File -Parent
    $parts = foreach ($item in Get-ChildItem -LiteralPath $folder -File -Recurse -Depth 1 | Sort-Object { [IO.Path]::GetRelativePath($folder, $_.FullName) }) {
        [IO.Path]::GetRelativePath($folder, $item.FullName)
        [IO.File]::ReadAllText($item.FullName).Replace("`r`n", "`n").TrimEnd()
    }
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes(($parts -join "`0"))))
}

function Get-LambekChangingCommand {
    # The commands of the scripts of an action that change something (they take -WhatIf). A function of the pack itself is
    # not known yet, and is checked when the action is simulated, as in every pack
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [hashtable] $Action,

        [AllowEmptyCollection()]
        [AllowNull()]
        [string[]] $Allowed
    )

    $lines = @($Action['Template']) + @($Action['Templates'] | Where-Object { $_ } | ForEach-Object { $_.Values })
    $text = @($lines | Where-Object { $_ }) -join "`n"
    foreach ($name in @($Allowed | Where-Object { $_ })) {
        if ($text -notmatch "(?i)(?<![\w-])$([regex]::Escape($name))(?![\w-])") { continue }
        $command = Get-Command -Name $name -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($command -and $command.Parameters -and $command.Parameters.ContainsKey('WhatIf')) { $name }
    }
}
