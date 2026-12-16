function Get-LambekMemoryTerm {
    param(
        [string] $Text,
        [string] $Language = 'auto'
    )

    # The words of a request, then its entities as they were said: ".tmp" and "C:\Temp" tell two requests apart
    $request = Read-LambekRequest -Text (Repair-LambekPhrase -Text $Text) -Original $Text -Language $Language
    $terms = [System.Collections.Generic.List[string]]::new()
    foreach ($term in $request.Terms) { $terms.Add([string] $term) }
    foreach ($entity in $request.Entities) {
        $terms.Add("$($entity.Type):$((Format-LambekValue -Value $entity.Value).ToLowerInvariant())")
    }
    [pscustomobject]@{ Language = $request.Language; Terms = [string[]] $terms.ToArray() }
}
