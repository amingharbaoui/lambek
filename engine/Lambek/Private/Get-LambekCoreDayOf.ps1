function Get-LambekCoreDayOf {
    param([string] $Core)

    $bar = $Core.LastIndexOf('|')
    if ($bar -lt 0) { return '' }
    return $Core.Substring($bar + 1)
}
