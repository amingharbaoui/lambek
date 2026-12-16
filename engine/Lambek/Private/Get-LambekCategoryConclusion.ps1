function Get-LambekCategoryConclusion {
    param([pscustomobject] $Item, [string] $Shape, [switch] $Usual)

    # What an answer says, in the shape of a thing told: "Socrate est-il mortel ?" answered yes is
    # "category(is|name:socrate|mortel)", answered "normalement oui" is "category(usual:is|name:tweety|v:voler)"
    $said = $Item.PSObject.Copy()
    $said.Kind = $Shape
    $said | Add-Member -NotePropertyName Default -NotePropertyValue ([bool] $Usual) -Force
    return "category($(Get-LambekCategorySignature -Item $said))"
}
