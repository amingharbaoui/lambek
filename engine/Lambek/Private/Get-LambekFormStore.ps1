function Get-LambekFormStore {
    # The turns of phrase learned from the user's own rephrasings, by language:
    # the sentence not understood, its values taken out, and the sentence that said the same and was understood
    if ($null -eq $script:Forms) {
        $script:Forms = @{}
        if (Test-Path -LiteralPath $script:FormsPath -PathType Leaf) {
            try { $script:Forms = Get-Content -LiteralPath $script:FormsPath -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable }
            catch { Write-Warning "The turns of phrase learned in $script:FormsPath could not be read: $($_.Exception.Message)" }
        }
    }
    return $script:Forms
}
