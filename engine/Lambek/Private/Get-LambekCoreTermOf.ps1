function Get-LambekCoreTermOf {
    param([string] $Core)

    # What a key says, without the day it is about: "pleuvoir(agent("il"))|2026-10-06" is "pleuvoir(agent("il"))"
    $bar = $Core.LastIndexOf('|')
    if ($bar -lt 0) { return $Core }
    return $Core.Substring(0, $bar)
}
