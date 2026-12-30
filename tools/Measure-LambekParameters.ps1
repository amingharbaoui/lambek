<#
.SYNOPSIS
    Counts the parameters of Lambek: the numbers it learned from data and uses to read or to speak.
.DESCRIPTION
    Reads the model files of the module and counts what they hold, part by part and language by language. Four kinds of
    parameters: the weights of the models that say what each word is (its class, its form, its lemma), the weights of the
    small proposer (it may only propose an action, never decide), the values that say how well a sentence sounds, and the counts: how
    often a word, a form or a meaning was seen.
    What Lambek knows (words, definitions, facts) is data, not parameters, and is not counted here.
    tools/Update-LambekReadme.ps1 writes the counts in the README.
.EXAMPLE
    ./tools/Measure-LambekParameters.ps1
#>
[CmdletBinding()]
[OutputType([pscustomobject])]
param()

$ErrorActionPreference = 'Stop'
$module = Join-Path $PSScriptRoot '../engine/Lambek'
Import-Module "$module/Lambek.psd1"
$data = Join-Path $module 'Data'

# The lines of a file that is gzip or plain text
function Read-Line([string] $Path) {
    $stream = [IO.File]::OpenRead($Path)
    if ($Path.EndsWith('.gz')) { $stream = [IO.Compression.GZipStream]::new($stream, [IO.Compression.CompressionMode]::Decompress) }
    $reader = [IO.StreamReader]::new($stream)
    try { while ($null -ne ($line = $reader.ReadLine())) { $line } } finally { $reader.Dispose() }
}

# The numbers written in the columns of a file of counts, its headings left out
function Measure-Number([string] $Path) {
    $count = 0L
    foreach ($line in Read-Line $Path) {
        if ($line.StartsWith('#')) { continue }
        foreach ($column in @($line.Split("`t") | Select-Object -Skip 1)) { if ($column -match '^\d+(\.\d+)?$') { $count++ } }
    }
    $count
}

$rows = [System.Collections.Generic.List[object]]::new()
$counts = @{}
foreach ($file in Get-ChildItem "$data/Forms" -Filter '*.forms.gz' | Sort-Object Name) {
    $model = [LambekForms]::Load($file.FullName)
    $rows.Add([pscustomobject]@{ Part = 'Words'; Language = $model.Language; Parameters = [long] ($model.Tagger.WeightCount + $model.Lemmatiser.WeightCount) })
    foreach ($forms in $model.Paradigms.Values) { $counts[$model.Language] += [long] $forms.Count }
}
foreach ($file in Get-ChildItem "$data/Speech" -Filter '*.fluency.gz' | Sort-Object Name) {
    $model = [LambekFluency]::Load($file.FullName)
    $rows.Add([pscustomobject]@{ Part = 'Fluency'; Language = $model.Language; Parameters = [long] $model.Size() })
}
$proposer = Get-Content -LiteralPath "$data/proposer.json" -Raw | ConvertFrom-Json -AsHashtable
$shape = 0L
foreach ($name in $proposer['Weights'].Keys) {
    $shape += [long] $proposer['Weights'][$name]['Rows'] * $proposer['Weights'][$name]['Columns']
}
$rows.Add([pscustomobject]@{ Part = 'Proposer'; Language = ''; Parameters = $shape })
foreach ($file in Get-ChildItem "$data/Forms", "$data/Speech", "$data/Knowledge" -File | Where-Object Name -Match '\.(things\.gz|counts\.gz|questions)$') {
    $counts[$file.Name.Split('.')[0]] += Measure-Number $file.FullName
}
foreach ($language in $counts.Keys | Sort-Object) { $rows.Add([pscustomobject]@{ Part = 'Counts'; Language = $language; Parameters = [long] $counts[$language] }) }
$rows
