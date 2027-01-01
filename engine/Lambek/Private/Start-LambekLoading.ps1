function Start-LambekLoading {
    # Begins to read, all together and in the background, the files the first message needs (Native/Loading.cs), once a
    # session. The first message then waits for the longest one only
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Reads files of the module into memory and changes nothing on the system.')]
    [CmdletBinding()]
    param()

    if ($script:LoadingBegun) { return }
    $script:LoadingBegun = $true
    $data = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../Data'))
    $languages = [string[]] @(Get-LambekAvailableLanguage)
    # (what is already read stays as it is)
    $facts = $(if ($null -eq $script:FactBase) { Join-Path (Join-Path $data 'Knowledge') 'wikidata.facts.gz' } else { '' })
    $missing = [string[]] @($languages | Where-Object { -not ($script:FormModels -and $script:FormModels.ContainsKey($_)) })
    [LambekLoading]::Begin($facts, (Join-Path $data 'Forms'), $missing)
    foreach ($language in $languages) {
        if (-not ($script:Fluency -and $script:Fluency.ContainsKey($language))) { [LambekLoading]::BeginFluency((Join-Path (Join-Path $data 'Speech') "$language.fluency.gz")) }
        Get-LambekDictionary -Language $language -Background
    }
}
