function Get-LambekAccentClass {
    # Each letter with the accents it takes in the languages Lambek reads (French, Spanish, Portuguese, Italian, German, Dutch)
    return @{
        a = '[a\u00e0\u00e1\u00e2\u00e3\u00e4]'; e = '[e\u00e8\u00e9\u00ea\u00eb]'; i = '[i\u00ec\u00ed\u00ee\u00ef]'
        o = '[o\u00f2\u00f3\u00f4\u00f5\u00f6]'; u = '[u\u00f9\u00fa\u00fb\u00fc]'; c = '[c\u00e7]'; n = '[n\u00f1]'
    }
}
