function Test-LambekPolicy {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]] $Paths
    )

    # The paths a step changes that the rules forbid, with the reason; a path is also read where it really leads, through
    # every link on the way (a symbolic link, a junction: "C:\Temp\sys" may be C:\Windows)
    if ($Paths.Count -eq 0) { return @() }
    $all = [System.Collections.Generic.List[string]]::new()
    foreach ($path in $Paths) {
        $all.Add($path)
        $real = Get-LambekRealPath -Path $path
        if ($real -and -not $all.Contains($real)) { $all.Add($real) }
    }
    $logic = Get-LambekKnowledge -Facts @{ changes = @($all | ForEach-Object { , @($_) }) }
    foreach ($row in $logic.Get('blocked')) {
        # The proof of the block, for "why?": the rule and the facts that gave it
        [pscustomobject]@{ Path = $row[0]; Reason = $row[1]; Proof = @($logic.Explain('blocked', [string[]] $row, 6)) }
    }
}
