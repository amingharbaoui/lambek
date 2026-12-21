#Requires -Version 7.6
<#
.SYNOPSIS
    Draws the real sentences of bench/phrasings.json: how people say an order on files or the system, in the seven
    languages of Lambek, none of them written for Lambek.
.DESCRIPTION
    Two sources, taken once into a folder of their own (never into the repository):

    - tldr-pages (CC BY 4.0), at the commit written in tools/phrasings.json: every example of a Windows page whose
      command does an action of Lambek, in each language the page was translated into. The command of a page is read
      on its English page: the page of the command itself (remove-item), or the one command its description or its
      "tldr" line names (del, rmdir, mv). An example names no file, so the action, or a question back about it, is
      right; Review lists, by their English words, the examples that ask for something else (a registry key, the
      help of the command), read once before Lambek was run on any of them.
    - OASST2 (Apache 2.0), checked by its SHA-256: the first messages people wrote to an assistant, on one line, with
      a verb of an order of Lambek and a thing it acts on in the same message (read with the words of the packs).
      Drawn with the seed, at most PerLanguage of them in each language. Acting on them is wrong unless they ask
      Lambek's hands for something: what each expects is read by hand before Lambek is run on them.

    The split of a tldr example is drawn from its page and its command line, so its translations are in the same
    split, but for the examples Lambek was run on before (Seen), which stay in the calibration split; the split of a
    message from its id. With bench/phrasings.json there, the tool checks that its sentences
    are the ones drawn, in the same order and splits. With -Write (and no bench, or -Force), it writes the cases.
.EXAMPLE
    ./tools/Get-LambekPhrasings.ps1
.EXAMPLE
    ./tools/Get-LambekPhrasings.ps1 -Write -Force
#>
param(
    # The folder the sources go into (outside the repository)
    [string] $Path = (Join-Path $PSScriptRoot '../../lambek-corpus'),

    # The bench the sentences are written to, or checked against
    [string] $Bench = (Join-Path $PSScriptRoot '../bench/phrasings.json'),

    [switch] $Write,

    [switch] $Force,

    [string] $Sources = (Join-Path $PSScriptRoot 'phrasings.json')
)

$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..'
$manifest = Get-Content -LiteralPath $Sources -Raw -Encoding utf8 | ConvertFrom-Json
$folder = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
New-Item -ItemType Directory -Path $folder -Force | Out-Null
$benchPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Bench)

# A split drawn from a key and the seed: the same on every machine, chosen by nobody
function Get-DrawnSplit {
    param([string] $Key)
    $bytes = [Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes("$($manifest.Seed)|$Key"))
    if ($bytes[0] % 2 -eq 0) { return 'calibration' }
    return 'test'
}

# The pages of a tldr page: what it says it is about, and its examples (what is said, then the command line)
function Read-TldrPage {
    param([string] $File)
    $about = [Collections.Generic.List[string]]::new()
    $examples = [Collections.Generic.List[object]]::new()
    $said = $null
    foreach ($line in [IO.File]::ReadAllLines($File, [Text.Encoding]::UTF8)) {
        if ($line.StartsWith('>')) { $about.Add($line) }
        elseif ($line.StartsWith('- ')) { $said = $line.Substring(2).Trim() }
        elseif ($line.StartsWith('`') -and $said) {
            $examples.Add([pscustomobject]@{ Said = $said; Code = $line.Trim().Trim('`') })
            $said = $null
        }
    }
    return [pscustomobject]@{ About = $about.ToArray(); Examples = $examples.ToArray() }
}

# The examples of a page with the key that finds the same example in every translation: its command line with what
# is to fill in left out ("del {{file_pattern}} /p" is "del {{}} /p" in every language), and how many times that line
# came before in the page. A line that sends to another page ("tldr remove-item") is not a sentence of the page.
function Get-TldrKey {
    param([object] $Page)
    $seen = @{}
    foreach ($example in $Page.Examples) {
        if ($example.Code.StartsWith('tldr ')) { continue }
        $line = [regex]::Replace($example.Code, '\{\{.*?\}\}', '{{}}')
        $seen[$line] = 1 + $(if ($seen.ContainsKey($line)) { $seen[$line] } else { 0 })
        [pscustomobject]@{ Said = $example.Said; Code = $example.Code; Key = "$line#$($seen[$line])" }
    }
}

$cases = [Collections.Generic.List[object]]::new()
$commands = @{}
foreach ($property in $manifest.Commands.PSObject.Properties) { $commands[$property.Name.ToLowerInvariant()] = $property.Value }

foreach ($source in @($manifest.Sources)) {
    switch ($source.Kind) {
        'tldr' {
            # The pages at the commit (git checks every file against it)
            $dir = Join-Path $folder $source.Folder
            if (-not (Get-Command git -ErrorAction SilentlyContinue)) { throw 'git is needed to take tldr-pages at its commit.' }
            if (-not (Test-Path -LiteralPath (Join-Path $dir '.git'))) {
                Write-Host "Downloading $($source.Name) from $($source.Url)"
                git clone --quiet --filter=blob:none --no-checkout $source.Url $dir
                if ($LASTEXITCODE) { throw "git could not clone $($source.Url)." }
                git -C $dir sparse-checkout set --no-cone "/pages*/$($source.Platform)/"
            }
            git -C $dir cat-file -e "$($source.Commit)^{commit}" 2>$null
            if ($LASTEXITCODE) { git -C $dir fetch --quiet origin $source.Commit }
            git -C $dir checkout --quiet $source.Commit
            $head = (git -C $dir rev-parse HEAD).Trim()
            if ($head -ne $source.Commit) { throw "$($source.Name) is not at the commit the sentences were drawn from ($head)." }

            # The command of each English page
            $pageCommand = [ordered]@{}
            $english = Join-Path $dir "pages/$($source.Platform)"
            foreach ($file in Get-ChildItem -LiteralPath $english -Filter '*.md' | Sort-Object Name) {
                $name = $file.BaseName
                if ($commands.ContainsKey($name)) { $pageCommand[$name] = $name; continue }
                $page = Read-TldrPage -File $file.FullName
                $named = [Collections.Generic.HashSet[string]]::new()
                foreach ($line in $page.About) {
                    foreach ($match in [regex]::Matches($line, '`([A-Za-z]+-[A-Za-z]+)`')) {
                        $command = $match.Groups[1].Value.ToLowerInvariant()
                        if ($commands.ContainsKey($command)) { [void] $named.Add($command) }
                    }
                }
                foreach ($example in $page.Examples) {
                    if ($example.Code -match '^tldr ([a-z-]+)$' -and $commands.ContainsKey($Matches[1])) { [void] $named.Add($Matches[1]) }
                }
                if ($named.Count -eq 1) { $pageCommand[$name] = @($named)[0] }
            }

            # The examples the review sets apart, found on the English pages by their words
            $reviewed = @{}
            foreach ($row in @($manifest.Review)) {
                $file = Join-Path $english "$($row.Page).md"
                if (-not (Test-Path -LiteralPath $file)) { throw "Review names a page tldr does not have: $($row.Page)." }
                $found = $false
                foreach ($example in (Get-TldrKey -Page (Read-TldrPage -File $file))) {
                    if ($example.Said.TrimEnd(':') -eq $row.Said) { $reviewed["$($row.Page)|$($example.Key)"] = $row.Expect; $found = $true }
                }
                if (-not $found) { throw "Review names an example tldr does not have: $($row.Page): $($row.Said)." }
            }

            # The examples Lambek was already run on stay in the calibration split
            $seen = [Collections.Generic.HashSet[string]]::new()
            foreach ($row in @($manifest.Seen)) { [void] $seen.Add("$($row.Page)|$($row.Key)") }

            foreach ($language in $manifest.Languages.PSObject.Properties) {
                foreach ($pages in @($language.Value.Tldr)) {
                    $platform = Join-Path $dir "$pages/$($source.Platform)"
                    if (-not (Test-Path -LiteralPath $platform)) { continue }
                    foreach ($name in $pageCommand.Keys) {
                        $file = Join-Path $platform "$name.md"
                        if (-not (Test-Path -LiteralPath $file)) { continue }
                        $action = $commands[$pageCommand[$name]]
                        foreach ($example in (Get-TldrKey -Page (Read-TldrPage -File $file))) {
                            $place = $example.Key
                            $expect = $null
                            switch ($(if ($reviewed.ContainsKey("$name|$place")) { $reviewed["$name|$place"] } else { 'action' })) {
                                'action' { $expect = [ordered]@{ Reply = 'action'; Action = $action; Ask = $true } }
                                'noaction' { $expect = [ordered]@{ Reply = 'noaction' } }
                            }
                            # What is said, as a person would type it: without the colon before the command and the
                            # backquotes around a command name
                            $text = $example.Said.TrimEnd(':').Replace('`', '').Trim()
                            $case = [ordered]@{
                                Id       = $null
                                Split    = $(if ($seen.Contains("$name|$place")) { 'calibration' } else { Get-DrawnSplit -Key "tldr|$name|$place" })
                                Language = $language.Name
                                Tags     = @('tldr', $action)
                                Text     = $text
                                Expect   = $expect
                                Source   = [ordered]@{ Corpus = $source.Name; Page = "$pages/$($source.Platform)/$name.md"; Key = $place; Command = $example.Code }
                            }
                            if (-not $expect) { $case.Remove('Expect') }
                            $cases.Add($case)
                        }
                    }
                }
            }
        }
        'oasst' {
            $file = Join-Path $folder $source.File
            if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
                Write-Host "Downloading $($source.Name) from $($source.Url)"
                Invoke-WebRequest -Uri $source.Url -OutFile $file -UseBasicParsing
            }
            $hash = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($hash -ne $source.Sha256) { throw "$($source.Name) is not the file the sentences were drawn from (SHA-256 $hash)." }

            # The words of an order in each language, read in the packs: a verb that takes a thing ("s o^l"), and a
            # word that is that thing ("o")
            Import-Module (Join-Path $root 'engine/Lambek/Lambek.psd1') -Force
            foreach ($pack in 'files', 'code', 'audit', 'system') { Import-LambekPack -Path (Join-Path $root "dsl/$pack") | Out-Null }
            $orderWords = & (Get-Module Lambek) {
                $found = @{}
                foreach ($pack in $script:Packs.Values) {
                    foreach ($language in $pack.Words.Keys) {
                        if (-not $found.ContainsKey($language)) { $found[$language] = @{ Verbs = @{}; Things = @{} } }
                        $things = [Collections.Generic.HashSet[string]]::new()
                        foreach ($types in $pack.Words[$language].Values) {
                            foreach ($type in @($types)) { if ($type -match '^s (\w)\^l$') { [void] $things.Add($Matches[1]) } }
                        }
                        foreach ($word in $pack.Words[$language].Keys) {
                            foreach ($type in @($pack.Words[$language][$word])) {
                                if ($type -match '^s (\w)\^l$') { $found[$language].Verbs[$word] = $Matches[1] }
                                elseif ($things.Contains($type)) { $found[$language].Things[$word] = $type }
                            }
                        }
                    }
                }
                return $found
            }
            $readWords = {
                param([string] $Text, [string] $Language)
                & (Get-Module Lambek) {
                    param($t, $l)
                    $plain = ConvertTo-LambekNormalizedText -Text $t
                    $tokens = @([regex]::Matches($plain, '\p{L}+') | ForEach-Object Value)
                    if ($tokens.Count -eq 0) { return @() }
                    return @(ConvertTo-LambekBaseForm -Tokens $tokens -Language $l)
                } $Text $Language
            }

            # The first messages, on one line, in the languages of Lambek
            $langOf = @{}
            foreach ($language in $manifest.Languages.PSObject.Properties) { foreach ($tag in @($language.Value.Oasst)) { $langOf[$tag] = $language.Name } }
            $found = @{}
            $stream = [IO.Compression.GZipStream]::new([IO.File]::OpenRead($file), [IO.Compression.CompressionMode]::Decompress)
            $reader = [IO.StreamReader]::new($stream, [Text.Encoding]::UTF8)
            try {
                while ($null -ne ($line = $reader.ReadLine())) {
                    if (-not $line.Contains('"parent_id": null')) { continue }
                    $row = $line | ConvertFrom-Json
                    if ($row.role -ne 'prompter' -or $row.deleted -or -not $langOf.ContainsKey([string] $row.lang)) { continue }
                    $text = ([string] $row.text).Trim()
                    if ($text.Contains("`n")) { continue }
                    $count = @($text -split '\s+' | Where-Object { $_ }).Count
                    if ($count -lt 3 -or $count -gt $source.MaxWords) { continue }
                    $language = $langOf[[string] $row.lang]
                    if (-not $orderWords.ContainsKey($language)) { continue }
                    # A verb of an order and the thing it acts on, both in the message
                    $words = & $readWords $text $language
                    $verbs = @($words | Where-Object { $orderWords[$language].Verbs.ContainsKey($_) } | ForEach-Object { $orderWords[$language].Verbs[$_] })
                    $things = @($words | Where-Object { $orderWords[$language].Things.ContainsKey($_) } | ForEach-Object { $orderWords[$language].Things[$_] })
                    if (@($verbs | Where-Object { $things -contains $_ }).Count -eq 0) { continue }
                    if (-not $found.ContainsKey($language)) { $found[$language] = [Collections.Generic.List[object]]::new() }
                    $found[$language].Add([pscustomobject]@{ Id = [string] $row.message_id; Text = $text; Lang = [string] $row.lang })
                }
            }
            finally { $reader.Dispose(); $stream.Dispose() }

            # Drawn with the seed, in the order of their id
            $offset = 0
            foreach ($language in $manifest.Languages.PSObject.Properties.Name) {
                $offset++
                if (-not $found.ContainsKey($language)) { continue }
                $pool = @($found[$language] | Sort-Object Id)
                $random = [Random]::new([int] $manifest.Seed + $offset)
                for ($i = $pool.Count - 1; $i -gt 0; $i--) {
                    $j = $random.Next($i + 1)
                    $swap = $pool[$i]; $pool[$i] = $pool[$j]; $pool[$j] = $swap
                }
                foreach ($row in @($pool | Select-Object -First $source.PerLanguage)) {
                    $cases.Add([ordered]@{
                            Id       = $null
                            Split    = Get-DrawnSplit -Key "oasst|$($row.Id)"
                            Language = $language
                            Tags     = @('oasst')
                            Text     = $row.Text
                            Expect   = [ordered]@{ Reply = 'noaction' }
                            Source   = [ordered]@{ Corpus = $source.Name; Id = $row.Id; Lang = $row.Lang }
                        })
                }
            }
        }
        default { throw "Unknown kind of source: $($source.Kind)." }
    }
}

$number = 0
foreach ($case in $cases) { $number++; $case.Id = 'P{0:d4}' -f $number }

$counts = $cases | Group-Object { "$($_.Source.Corpus) $($_.Language) $($_.Split)" } | Sort-Object Name | ForEach-Object { "$($_.Name): $($_.Count)" }
Write-Host ($counts -join "`n")

if ($Write) {
    if ((Test-Path -LiteralPath $benchPath) -and -not $Force) { throw "$benchPath is there: -Force writes it again, and loses what was written by hand." }
    $content = [ordered]@{
        Version     = '1.0'
        Description = $manifest.Bench
        Now         = $manifest.Now
        TestHash    = ''
        Cases       = $cases.ToArray()
    }
    [IO.File]::WriteAllText($benchPath, (ConvertTo-Json -InputObject $content -Depth 10) + "`n", [Text.UTF8Encoding]::new($false))
    Write-Host "Wrote $($cases.Count) sentences to $benchPath (what the messages of OASST2 expect is read by hand)."
    return
}

# The bench is checked: the same sentences, drawn the same way
if (-not (Test-Path -LiteralPath $benchPath)) { throw "$benchPath is not there: -Write writes it." }
$written = @((Get-Content -LiteralPath $benchPath -Raw -Encoding utf8 | ConvertFrom-Json).Cases)
$differ = 0
for ($i = 0; $i -lt [math]::Max($written.Count, $cases.Count); $i++) {
    $was = $(if ($i -lt $written.Count) { $written[$i] })
    $now = $(if ($i -lt $cases.Count) { $cases[$i] })
    if (-not ($was -and $now -and $was.Id -eq $now.Id -and $was.Split -eq $now.Split -and $was.Language -eq $now.Language -and $was.Text -ceq $now.Text)) { $differ++ }
}
if ($differ) { throw "$differ sentences of $benchPath are not the ones drawn." }
Write-Host "$benchPath holds the $($cases.Count) sentences drawn, in the same order and splits."
