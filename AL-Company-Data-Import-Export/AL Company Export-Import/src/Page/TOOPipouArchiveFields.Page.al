page 51010 "TOO Pipou Archive Fields"
{
    ApplicationArea = All;
    Caption = 'Pipou Archive Tables Fields', Comment = 'Champs de tables archive Pipou';
    DeleteAllowed = false;
    InsertAllowed = false;
    PageType = List;
    SourceTable = "TOO Pipou Archive Fields";

    layout
    {
        area(Content)
        {
            repeater(Lst)
            {
                field("Field ID"; Rec."Field ID")
                {
                    Editable = false;
                }
                field("Field Name"; Rec."Field Name")
                {
                    Editable = false;
                }
                field("Field Caption"; Rec."Field Caption")
                {
                    Editable = false;
                }
                field("Field Type"; Rec."Field Type")
                {
                    Editable = false;
                }
                field("Max Length"; Rec."Max Length")
                {
                    Editable = false;
                }
                field(Kind; Rec.Kind)
                {
                    Editable = false;
                }
                field(Masked; Rec.Masked)
                {
                    Editable = false;
                }
                field("Use Dictionary"; Rec."Use Dictionary")
                {
                    Editable = false;
                }
                field("Dictionary File Name"; Rec."Dictionary File Name")
                {
                    Editable = false;
                }
                field(MissingMatch; MatchSymbol)
                {
                    Caption = 'Match', Comment = 'Correspondance';
                    ToolTip = 'Indicates whether the archived field matches a field of the current table definition: a check mark for a match, a no-entry sign for a mismatch.', Comment = 'Indique si le champ archivé correspond à un champ de la définition actuelle de la table : une coche pour une correspondance, un sens interdit sinon.';
                    Editable = false;
                    Width = 2;
                }
                field("Matched Table ID"; Rec."Matched Table ID")
                {
                    Editable = false;
                } // for calcfield
                field("Matched Field ID"; Rec."Matched Field ID")
                {
                    trigger OnValidate()
                    begin
                        if Rec."Matched Field ID" <> 0 then
                            MatchSymbol := '✅'
                        else
                            MatchSymbol := '⛔';
                    end;
                }
                field("Matched Field Name"; Rec."Matched Field Name") { }
            }
        }
    }
    trigger OnAfterGetRecord()
    begin
        if Rec."Matched Field ID" <> 0 then
            MatchSymbol := '✅'
        else
            MatchSymbol := '⛔';
    end;

    var
        MatchSymbol: Text[2];
}