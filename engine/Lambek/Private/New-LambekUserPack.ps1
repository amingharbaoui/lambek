function New-LambekUserPack {
    # The text of a new pack.json for the user to copy, which works as it is ("show the uptime"): a name and a type no
    # pack has, and an example no pack answers yet while there is one. Nothing is written
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Returns a text and changes nothing.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    $taken = @($script:Packs.Values | ForEach-Object { Get-LambekPackRequest -Actions $_.Actions })
    $examples = @(Get-LambekPackExample)
    $example = $examples | Where-Object { "show the $($_.Word)" -notin $taken } | Select-Object -First 1
    if (-not $example) { $example = $examples[0] }

    # my-pack, my-pack-2... (a type is written with letters only: mypack, mypackb)
    $number = 1
    while ($number -lt 26) {
        $name = $(if ($number -eq 1) { 'my-pack' } else { "my-pack-$number" })
        if (-not $script:Packs.Contains($name) -and -not (Test-Path -LiteralPath (Join-Path $script:UserPacks.Path $name))) { break }
        $number++
    }
    $values = @{
        Name    = $name
        Type    = 'mypack' + $(if ($number -eq 1) { '' } else { [string] [char] (96 + $number) })
        Number  = $(if ($number -eq 1) { '' } else { " $number" })
        Word    = $example.Word
        Mot     = $example.Mot
        Le      = $example.Le
        About   = $example.About
        Sujet   = $example.Sujet
        Command = $example.Command
        Columns = $example.Columns
    }
    $text = [regex]::Replace((Get-LambekPackStarter), '<(\w+)>', { param($match) $values[$match.Groups[1].Value] })
    return [pscustomobject]@{ Name = $name; Text = $text; Requests = @{ en = "show the $($example.Word)"; fr = "affiche $($example.Le)$($example.Mot)" } }
}

function Get-LambekPackRequest {
    # The requests the actions of a pack answer, as their examples say them, to tell when two packs answer the same
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowEmptyCollection()]
        [AllowNull()]
        [object[]] $Actions
    )

    foreach ($action in @($Actions | Where-Object { $_ -and $_['Examples'] -is [System.Collections.IDictionary] })) {
        foreach ($sentence in @($action.Examples.Values | ForEach-Object { $_ })) { ([string] $sentence).Trim().ToLowerInvariant() }
    }
}

function Get-LambekPackExample {
    # What an example pack may show: commands that only read, on every system
    @{ Word = 'uptime'; Mot = 'uptime'; Le = "l'"; Command = 'Get-Uptime'; Columns = 'Days, Hours, Minutes'; About = 'How long this computer has been on.'; Sujet = "Le temps depuis l'allumage de cet ordinateur." }
    @{ Word = 'timezone'; Mot = 'fuseau'; Le = 'le '; Command = 'Get-TimeZone'; Columns = 'Id, DisplayName'; About = 'The time zone of this computer.'; Sujet = 'Le fuseau horaire de cet ordinateur.' }
    @{ Word = 'culture'; Mot = 'culture'; Le = 'la '; Command = 'Get-Culture'; Columns = 'Name, DisplayName'; About = 'The language this computer writes dates and numbers in.'; Sujet = 'La langue des dates et des nombres de cet ordinateur.' }
    @{ Word = 'guid'; Mot = 'guid'; Le = 'le '; Command = 'New-Guid'; Columns = 'Guid'; About = 'A new unique identifier.'; Sujet = 'Un nouvel identifiant unique.' }
}

function Get-LambekPackStarter {
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return @'
{
  "Name": "<Name>",
  "Version": "0.1.0",
  "Description": "<About>",
  "Category": {
    "en": { "Title": "My pack<Number>", "Summary": "<About>", "Examples": ["show the <Word>"] },
    "fr": { "Title": "Mon pack<Number>", "Summary": "<Sujet>", "Examples": ["affiche <Le><Mot>"] }
  },
  "Types": {
    "<Type>": { "en": "Show what?", "fr": "Afficher quoi ?" }
  },
  "Words": {
    "en": { "show": ["s <Type>^l"], "<Word>": ["<Type>"] },
    "fr": { "afficher": ["s <Type>^l"], "<Mot>": ["<Type>"] }
  },
  "Commands": ["<Command>", "Select-Object"],
  "Actions": [
    {
      "Id": "<Name>.show",
      "Risk": "low",
      "Title": { "en": "Show the <Word>", "fr": "Afficher <Le><Mot>" },
      "Verbs": ["show", "afficher"],
      "Examples": { "en": ["show the <Word>"], "fr": ["affiche <Le><Mot>"] },
      "Parameters": [],
      "Template": ["<Command> | Select-Object <Columns>"],
      "Say": { "en": ["show the <Word>"], "fr": ["afficher <Le><Mot>"] }
    }
  ]
}
'@
}
