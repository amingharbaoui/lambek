<#
.SYNOPSIS
    Counts the parameters of Lambek: the numbers it learned from data and uses to read or to speak.
.DESCRIPTION
    Reads the model files of the module and counts what they hold, part by part and language by language. Three kinds of
    parameters: the weights of the models that say what each word is (its class, its form, its lemma), the weights of the
    small proposer (it may only propose an action, never decide), and the values that say how well a sentence sounds.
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

$rows = [System.Collections.Generic.List[object]]::new()
foreach ($file in Get-ChildItem "$data/Forms" -Filter '*.forms.gz' | Sort-Object Name) {
    $model = [LambekForms]::Load($file.FullName)
    $rows.Add([pscustomobject]@{ Part = 'Words'; Language = $model.Language; Parameters = [long] ($model.Tagger.WeightCount + $model.Lemmatiser.WeightCount) })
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
$rows
