<#
.SYNOPSIS
    Writes the tables of the README again: the results and the count of the parameters.
.DESCRIPTION
    Reads the last results of the benchmarks (bench/results.json), counts the parameters
    (tools/Measure-LambekParameters.ps1) and writes both tables between their marks in README.md. Run it after a
    benchmark or after a model was learned again, then draw the figures: python tools/draw_figures.py
.EXAMPLE
    ./tools/Update-LambekReadme.ps1
#>
[CmdletBinding(SupportsShouldProcess)]
param()

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$results = Get-Content -LiteralPath "$root/bench/results.json" -Raw | ConvertFrom-Json
$counted = @(& "$PSScriptRoot/Measure-LambekParameters.ps1")
$plain = [cultureinfo]::InvariantCulture
$version = (Import-PowerShellDataFile -LiteralPath "$root/engine/Lambek/Lambek.psd1").ModuleVersion
$day = [datetime]::Now.ToString('MMMM d, yyyy', $plain)

function Format-Shape([string] $Template, [object[]] $Values) { [string]::Format($plain, $Template, $Values) }

# At most how many are wrong, 95 % sure (Clopper-Pearson, one side), rounded up
function Get-Bound([int] $Wrong, [int] $Cases) {
    $low = 0.0; $high = 1.0
    foreach ($pass in 1..60) {
        $rate = ($low + $high) / 2; $term = [math]::Pow(1 - $rate, $Cases); $sum = $term
        for ($i = 1; $i -le $Wrong; $i++) { $term *= ($Cases - $i + 1) / $i * $rate / (1 - $rate); $sum += $term }
        if ($sum -gt 0.05) { $low = $rate } else { $high = $rate }
    }
    Format-Shape '{0:0.0}%' @([math]::Ceiling(1000 * $high) / 10)
}

$sum = { param($Name) ($counted | Where-Object Part -EQ $Name | Measure-Object -Property Parameters -Sum).Sum }
$many = { param($Name) @($counted | Where-Object Part -EQ $Name).Count }
$number = { param($Count) ([long] $Count).ToString('N0', $plain) }
$share = { param($Count, $Cases) Format-Shape '{0} ({1:0}%)' @($Count, (100 * $Count / $Cases)) }

$blocks = @{
    results    = @(
        '| Benchmark | Lambek is right when it... | Sentences | Right | No answer | Wrong | Wrong at most |'
        '|---|---|---:|---:|---:|---:|---:|'
        foreach ($row in $results.Rows) {
            foreach ($set in @($row.Do, $row.Refuse | Where-Object { $_ })) {
                $none = $(if ($set.PSObject.Properties['None']) { $set.None } else { '-' })
                "| $($row.Name) ($($row.Source)) | $($set.Is) | $($set.Cases) | $(& $share $set.Right $set.Cases) | $none | $($set.Wrong) | $(Get-Bound $set.Wrong $set.Cases) |"
            }
        }
    )
    parameters = @(
        "Lambek $version has **$(& $number ($counted | Measure-Object -Property Parameters -Sum).Sum) parameters**, counted on $day. Table 2 says what they do, and Figure 3 looks inside those that read words."
        ''
        "**Table 2.** The parameters of Lambek $version."
        ''
        '| Part | Parameters | What they do | Learned from |'
        '|---|---:|---|---|'
        "| Words, $(& $many 'Words') languages | $(& $number (& $sum 'Words')) | Say what each word is in its sentence (noun, verb, plural, past) and its dictionary form | Universal Dependencies |"
        "| Fluency, French and English | $(& $number (& $sum 'Fluency')) | Say how natural a sentence sounds, to choose between two ways of saying the same answer | Mozilla Common Voice, Europarl |"
        "| Counts, $(& $many 'Counts') languages | $(& $number (& $sum 'Counts')) | Say how often a word, a form or a meaning was seen, to prefer the usual one | Universal Dependencies, Tatoeba, Leipzig Corpora, Mintaka and others |"
        "| Proposer | $(& $number (& $sum 'Proposer')) | Suggest a harmless action when the grammar cannot read a sentence; it never decides | Examples of the packs, varied |"
    )
}

$readme = "$root/README.md"
$text = [IO.File]::ReadAllText($readme)
foreach ($name in $blocks.Keys) {
    $pattern = "(?s)(<!-- $name -->\r?\n).*?(<!-- /$name -->)"
    if ($text -notmatch $pattern) { throw "README.md has no place for: $name" }
    $body = $blocks[$name] -join "`n"
    $text = [regex]::Replace($text, $pattern, { param($found) $found.Groups[1].Value + $body + "`n" + $found.Groups[2].Value })
}
if ($PSCmdlet.ShouldProcess('README.md', 'Write the tables')) { [IO.File]::WriteAllText($readme, $text) }
