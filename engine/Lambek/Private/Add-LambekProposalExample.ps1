function Add-LambekProposalExample {
    <#
    .SYNOPSIS
        Teaches the adapter of the user one request the user confirmed (text -> action): a few gradient steps on
        A and B of the adapter only. The base file is never written. To forget everything learned this way,
        remove the adapter file: the proposer is then the base again, exactly.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Action,

        [ValidateRange(1, 200)]
        [int] $Steps = 12,

        [string] $Path,

        [string] $AdapterPath
    )

    $paths = Get-LambekProposerPath -Path $Path -AdapterPath $AdapterPath
    if (-not (Test-Path -LiteralPath $paths.Path -PathType Leaf)) { return }
    $model = [LambekTransformer]::Load([System.IO.File]::ReadAllText($paths.Path))
    if ($model.ClassIndex($Action) -lt 0) { return }

    # The adapter of this base, or a new one (rank 4, B = 0: it starts as the base itself).
    # One trained on an older base is started again from the requests it kept
    $adapter = $model.NewAdapter('user', 4, 8.0, 2021, $true)
    if (Test-Path -LiteralPath $paths.AdapterPath -PathType Leaf) {
        $old = [LambekAdapter]::Load([System.IO.File]::ReadAllText($paths.AdapterPath))
        if ($old.Base -eq $model.Fingerprint()) { $adapter = $old }
        else {
            for ($i = 0; $i -lt $old.Texts.Count; $i++) {
                if ($model.ClassIndex($old.Labels[$i]) -ge 0) {
                    $adapter.Texts.Add($old.Texts[$i])
                    $adapter.Labels.Add($old.Labels[$i])
                }
            }
        }
    }
    $model.Attach($adapter)
    $losses = $model.Learn($adapter, $Text, $Action, $Steps, 0.01)

    $folder = Split-Path -Path $paths.AdapterPath -Parent
    if (-not (Test-Path -LiteralPath $folder -PathType Container)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
    [System.IO.File]::WriteAllText($paths.AdapterPath, $adapter.Save(), [System.Text.UTF8Encoding]::new($false))
    [pscustomobject]@{
        Examples = $adapter.Texts.Count
        Loss     = [math]::Round($losses[$losses.Length - 1], 4)
        Path     = $paths.AdapterPath
    }
}
