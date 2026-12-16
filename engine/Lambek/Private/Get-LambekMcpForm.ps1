function Get-LambekMcpForm {
    param(
        [string[]] $Words,
        [hashtable] $BaseForms
    )

    foreach ($word in $Words) {
        $word
        if ($BaseForms.ContainsKey($word) -and $BaseForms[$word] -ne $word) { $BaseForms[$word] }
    }
}
