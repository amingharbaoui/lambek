function ConvertTo-LambekRenameAtomView {
    param([LambekRenameAtom] $Atom)

    # One piece of the program, with only the fields its kind uses
    $view = [ordered]@{ Kind = $Atom.Kind; Text = $Atom.Key; Cost = $Atom.Cost }
    switch ($Atom.Kind) {
        'Const' { $view['Value'] = $Atom.Text }
        'Substr' {
            $view['From'] = $Atom.From.Key
            $view['To'] = $Atom.To.Key
            $view['Case'] = $Atom.Case
            if ($Atom.Case -eq 'Number') { $view['Width'] = $Atom.Width }
        }
        'Extension' { $view['Case'] = $Atom.Case }
        'Counter' {
            $view['Start'] = $Atom.Start
            $view['Width'] = $Atom.Width
        }
        'Date' { $view['Format'] = $Atom.Format }
    }
    return [pscustomobject] $view
}
