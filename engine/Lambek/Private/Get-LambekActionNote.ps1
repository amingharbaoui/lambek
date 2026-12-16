function Get-LambekActionNote {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable] $Action,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $Parameters,

        [Parameter(Mandatory)]
        [string] $Language
    )

    # How the action goes about it, when the pack says: one text, or lines that hold under a condition
    if (-not $Action.ContainsKey('Note') -or -not $Action.Note.ContainsKey($Language)) { return [string[]] @() }
    $notes = foreach ($line in @($Action.Note[$Language])) {
        if ($line -match '^(?<condition>(?:[?!][A-Za-z]+(?:=[\w.-]+)?\s+)+)(?<text>.*)$') {
            if (Test-LambekCondition -Condition $Matches['condition'] -Parameters $Parameters) { $Matches['text'] }
        }
        else { $line }
    }
    return [string[]] @($notes)
}
