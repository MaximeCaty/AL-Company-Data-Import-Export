enum 51006 "TOO Table Match Status"
{
    Extensible = true;

    value(0; " ") { }
    value(10; Full)
    {
        Caption = '✅ Full', Comment = '✅ Complet';
    }
    value(20; Partial)
    {
        Caption = '⚠️ Partial', Comment = '⚠️ Partiel';
    }
    value(30; Missing)
    {
        Caption = '⛔ Missing', Comment = '⛔ Manquant';
    }
}