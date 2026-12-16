function Get-LambekSpeechSatellite {
    # The satellites, each a measure of a way of saying it, between 0 and 1 among the ways that were read right:
    # Fluency, how the language sounds word by word; Whole, how it sounds as a whole (a short sentence is likelier);
    # Brevity, the fewest words; First, the answer before the reasons; Again, the name not said twice when it
    # could be said shortly
    return @('Fluency', 'Whole', 'Brevity', 'First', 'Again')
}
