function Get-LambekComparisonForm {
    param([pscustomobject] $Item, [switch] $Not)

    # The shape the checker reads: compare(more|grand|name:rex|name:max), "notmore" for what is not more; as much as,
    # compare(atleast|grand|name:rex|name:max), "notatleast"; one done on a day, date(time:arriver|name:rex|2026-10-18)
    if ($Item.Kind -in 'dated', 'askdated') { return "date($($Item.Of)|$($Item.Who.Key)|$($Item.Day))" }
    $how = $(if ($Item.PSObject.Properties['Equal'] -and $Item.Equal) { 'atleast' } else { 'more' })
    return "compare($(if ($Not) { "not$how" } else { $how })|$($Item.Of)|$($Item.Greater.Key)|$($Item.Smaller.Key))"
}
