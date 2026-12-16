function ConvertTo-LambekWorldReply {
    # The answer, then the fact it comes from: the thing, the property, the values, and where and when it was read
    # (the slice of Wikidata Lambek carries, or Wikidata asked on that day)
    param([string] $Language, [string] $Thing, [string] $Id, [string] $Property, [string] $PropertyName, [string[]] $Values, [string] $Day, [switch] $Inverse, [switch] $Online)
    $answer = "$($Values -join ', ')."
    $shown = $(if ($Inverse) { "$($Values -join ', ') -> $PropertyName -> $Thing" } else { "$Thing -> $PropertyName -> $($Values -join ', ')" })
    $where = $(if ($Online) { "Wikidata, $Id, $Day" } elseif ($Day) { "Wikidata, $Day" } else { 'Wikidata' })
    [pscustomobject]@{
        Language = $Language
        Reply    = "$($answer.Substring(0, 1).ToUpperInvariant())$($answer.Substring(1))`n- $shown ($where)"
        Thing    = $Id
        Property = $Property
        Inverse  = [bool] $Inverse
        Online   = [bool] $Online
    }
}
