enum 51003 "TOO Compression Algo."
{
    // CARC chunk codecs (CARC.md §1.2) + the two automatic choices of the export
    Extensible = true;

    value(0; None) { }
    value(1; Gzip) { }
    value(3; zStandard) { }
    value(4; libbsc) { }
    value(5; "Auto (On-Premise)") { }
    value(6; "Auto (Cloud)") { }
}
