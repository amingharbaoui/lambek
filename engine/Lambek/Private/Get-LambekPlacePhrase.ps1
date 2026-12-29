function Get-LambekPlacePhrase {
    # The places a text says, as the forms of its language read them: a preposition (At), then the noun (Noun), what is
    # said of it before and after (Around), and where the words of the place end (Last)
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        # The words of the text, as ReadText of the forms model gives them
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Read
    )

    for ($i = 1; $i -lt $Read.Count - 1; $i++) {
        if ($Read[$i].Upos -ne 'ADP') { continue }
        $last = $i + 1
        while ($last -lt $Read.Count - 1 -and $Read[$last].Upos -in 'DET', 'PRON', 'ADJ', 'NUM') { $last++ }
        if ($Read[$last].Upos -ne 'NOUN' -or $last - $i -gt 4) { continue }
        $noun = $last
        while ($last -lt $Read.Count - 1 -and $Read[$last + 1].Upos -eq 'ADJ') { $last++ }
        [pscustomobject]@{
            At     = $i
            Noun   = $Read[$noun]
            Around = @(for ($j = $i + 1; $j -le $last; $j++) { if ($j -ne $noun) { $Read[$j] } })
            Last   = $last
        }
    }
}
