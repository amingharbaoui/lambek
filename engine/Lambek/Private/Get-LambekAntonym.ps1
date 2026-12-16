function Get-LambekAntonym {
    param([string] $Language)

    # The adjectives of a language that say the contrary of each other, learned (tools/Learn-LambekAntonyms.ps1,
    # Data/Forms/<language>.antonyms: two sources agreeing, each the only contrary of the other but for words of one
    # meaning): "petit" for "grand" and "grand" for "petit"; "small" for "big" and "large", which mean the same (All);
    # and the sources named; loaded once, nothing when there are none
    if ($null -eq $script:LearnedAntonyms) { $script:LearnedAntonyms = @{} }
    if ($script:LearnedAntonyms.ContainsKey($Language)) { return $script:LearnedAntonyms[$Language] }
    $pairs = [System.Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
    $all = [System.Collections.Generic.Dictionary[string, string[]]]::new([StringComparer]::Ordinal)
    $add = { param($a, $b) if ($all.ContainsKey($a)) { $all[$a] = [string[]] @(@($all[$a]) + $b) } else { $all[$a] = [string[]] @($b) } }
    $sources = [System.Collections.Generic.List[string]]::new()
    $english = ''
    $through = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $path = Join-Path $PSScriptRoot "../Data/Forms/$Language.antonyms"
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        foreach ($line in [IO.File]::ReadAllLines([IO.Path]::GetFullPath($path), [Text.Encoding]::UTF8)) {
            if ($line.StartsWith('#source ')) { $sources.Add(($line.Substring(8) -split ',')[0].Trim()); continue }
            if ($line.StartsWith('#english ')) { $english = ($line.Substring(9) -split ',')[0].Trim(); continue }
            if (-not $line -or $line.StartsWith('#')) { continue }
            $a, $b, $how = $line.Split("`t")
            # (a pair read through English: its sources are Wiktionary and the English wordnet)
            if ($a -and $b -and $how -eq 'english') { [void] $through.Add("$a`t$b"); [void] $through.Add("$b`t$a") }
            if ($a -and $b) {
                if (-not $pairs.ContainsKey($a)) { $pairs[$a] = $b }
                if (-not $pairs.ContainsKey($b)) { $pairs[$b] = $a }
                & $add $a $b
                & $add $b $a
            }
        }
    }
    $named = @($sources | Where-Object { $_ })
    $found = [pscustomobject]@{
        Pairs = $pairs; All = $all; Source = ($named -join ', '); Through = $through
        English = $(if ($english) { (@($named | Select-Object -First 1) + @($english)) -join ', ' } else { '' })
    }
    $script:LearnedAntonyms[$Language] = $found
    return $found
}
