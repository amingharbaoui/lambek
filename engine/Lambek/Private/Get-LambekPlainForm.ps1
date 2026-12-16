function Get-LambekPlainForm {
    # The forms the model of a language knows, each without its accents, once
    param([string] $Language, $Forms)

    if ($null -eq $script:PlainForms) { $script:PlainForms = @{} }
    if ($script:PlainForms.ContainsKey($Language)) { return , $script:PlainForms[$Language] }
    $plainForms = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    if ($Forms.Lexicon) { foreach ($form in $Forms.Lexicon.Forms.Keys) { [void] $plainForms.Add((ConvertTo-LambekNormalizedText -Text "$form")) } }
    foreach ($form in $Forms.Tags.Keys) { [void] $plainForms.Add((ConvertTo-LambekNormalizedText -Text "$form")) }
    $script:PlainForms[$Language] = $plainForms
    return , $plainForms
}
