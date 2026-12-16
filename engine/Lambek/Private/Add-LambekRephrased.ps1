function Add-LambekRephrased {
    [CmdletBinding()]
    param(
        # The plan the user can run
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        # The request before it, that was not understood
        [Parameter(Mandatory)]
        [pscustomobject] $Previous
    )

    # A request not understood, then one understood that carries exactly the same values: the second may be the first
    # said another way. The pair travels with the plan, and is only learned once the user has run it
    if ($Plan.PSObject.Properties['Rephrased'] -or $Plan.Status -ne 'Ready' -or $Previous.Status -eq 'Ready') { return }
    if (@($Plan.Steps).Count -ne 1 -or @($Previous.Steps).Count -ne 1) { return }
    $before = @($Previous.Steps)[0]
    if ($before.PSObject.Properties['Act'] -and $before.Act -and $before.Act -ne 'Order') { return }
    if ("$($Plan.Original)" -ceq "$($Previous.Original)") { return }

    $failed = Read-LambekRequest -Text (Repair-LambekPhrase -Text "$($Previous.Original)") -Original "$($Previous.Original)" -Language 'auto'
    $said = Read-LambekRequest -Text (Repair-LambekPhrase -Text "$($Plan.Original)") -Original "$($Plan.Original)" -Language 'auto'
    if ($failed.Language -ne $said.Language) { return }
    $key = Get-LambekFormKey -Request $failed
    if ($key -eq (Get-LambekFormKey -Request $said)) { return }
    # Words of its own, not values alone: a path typed by itself teaches nothing
    if (@($failed.Tokens | Where-Object { $_ -notmatch '^_[a-z]+_$' }).Count -lt 2) { return }

    # Each value of one sentence is a value of the other, one for one, and there is at least one
    $theirs = @($failed.Entities)
    $mine = @($said.Entities)
    if ($mine.Count -eq 0 -or $mine.Count -ne $theirs.Count) { return }
    $taken = [bool[]]::new($theirs.Count)
    $slots = [System.Collections.Generic.List[int]]::new()
    foreach ($entity in $mine) {
        $at = -1
        for ($i = 0; $i -lt $theirs.Count; $i++) {
            if ($taken[$i] -or $theirs[$i].Type -ne $entity.Type) { continue }
            if ((Format-LambekValue -Value $theirs[$i].Value) -ne (Format-LambekValue -Value $entity.Value)) { continue }
            $at = $i
            break
        }
        if ($at -lt 0) { return }
        $taken[$at] = $true
        $slots.Add($at)
    }

    # The sentence understood, as it was written, with a numbered hole where each value stood
    $text = "$($Plan.Original)"
    $to = [System.Text.StringBuilder]::new()
    $from = 0
    for ($i = 0; $i -lt $mine.Count; $i++) {
        $raw = "$($mine[$i].Raw)"
        $at = $text.IndexOf($raw, $from, [System.StringComparison]::OrdinalIgnoreCase)
        if (-not $raw -or $at -lt 0) { return }
        [void] $to.Append($text.Substring($from, $at - $from).Replace('{', '{{').Replace('}', '}}')).Append("{$i}")
        $from = $at + $raw.Length
    }
    [void] $to.Append($text.Substring($from).Replace('{', '{{').Replace('}', '}}'))

    $Plan | Add-Member -NotePropertyName Rephrased -NotePropertyValue ([pscustomobject]@{
            Language = $failed.Language
            Key      = $key
            To       = $to.ToString()
            Slots    = $slots.ToArray()
            Said     = "$($Previous.Original)"
            Meaning  = "$($Plan.Original)"
        })
}
