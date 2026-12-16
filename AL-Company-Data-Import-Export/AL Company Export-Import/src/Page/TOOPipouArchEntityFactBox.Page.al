page 51029 "TOO Pipou Arch. Entity FactBox"
{
    ApplicationArea = All;
    Caption = 'Companies', Comment = 'Sociétés';
    Editable = false;
    PageType = ListPart;
    SourceTable = "TOO Pipou Archive Entity";

    layout
    {
        area(Content)
        {
            repeater(Entities)
            {
                field("Company Name"; Rec."Company Name") { }
                field("Total Records"; Rec."Total Records") { }
                field("Imported To Company"; Rec."Imported To Company") { }
                field("Imported At"; Rec."Imported At")
                {
                    Visible = false;
                }
            }
        }
    }
}
