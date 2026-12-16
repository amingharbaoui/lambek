function Test-LambekCategoryAnswer {
    param([string] $Text, [string] $Language)

    # "oui", "non, pas du tout": the answer to the question asked, yes or no; nothing for anything else
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $plain = ((ConvertTo-LambekNormalizedText -Text $Text) -replace '[^\p{L}\s]+', ' ' -replace '\s+', ' ').Trim()
    foreach ($pair in @(@('yes', $data['YesWords']), @('no', $data['NoWords']))) {
        foreach ($phrase in @($pair[1]) | Sort-Object { -"$_".Length }) {
            $words = ((ConvertTo-LambekNormalizedText -Text "$phrase") -replace '[^\p{L}\s]+', ' ' -replace '\s+', ' ').Trim()
            if ($plain -eq $words) { return $pair[0] }
        }
    }
    return $null
}
