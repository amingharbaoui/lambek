function Get-LambekPlainForm {
    # The forms the model of a language knows, each without its accents, once
    param([string] $Language, $Forms)

    if ($null -eq $script:PlainForms) { $script:PlainForms = @{} }
    if ($script:PlainForms.ContainsKey($Language)) { return , $script:PlainForms[$Language] }
    $plainForms = [LambekPlainText]::Forms($Forms)
    $script:PlainForms[$Language] = $plainForms
    return , $plainForms
}
