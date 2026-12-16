function Get-LambekDialogueWord {
    # The words a language whose dialogue was learned talks with in its general reading (Dialogue.General: "oder",
    # "nicht", "noch"), each alone and plain; none for a language whose dialogue is written, whose words are its own
    param([string] $Language)

    if ($null -eq $script:DialogueWords) { $script:DialogueWords = @{} }
    if ($script:DialogueWords.ContainsKey($Language)) { return , $script:DialogueWords[$Language] }
    $found = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $dialogue = (Get-LambekLexicon -Language $Language).Dialogue
    if ($dialogue -and $dialogue['Learned'] -and $dialogue['General']) {
        $pending = [System.Collections.Generic.Stack[object]]::new()
        $pending.Push($dialogue['General'])
        while ($pending.Count -gt 0) {
            $value = $pending.Pop()
            if ($value -is [string]) {
                foreach ($word in ((ConvertTo-LambekNormalizedText -Text $value).ToLowerInvariant() -split '\s+')) { if ($word -match '^\p{L}+$') { [void] $found.Add($word) } }
            }
            elseif ($value -is [System.Collections.IDictionary]) { foreach ($key in $value.Keys) { $pending.Push($value[$key]) } }
            elseif ($value -is [System.Collections.IEnumerable]) { foreach ($item in $value) { $pending.Push($item) } }
        }
    }
    $script:DialogueWords[$Language] = $found
    return , $found
}
