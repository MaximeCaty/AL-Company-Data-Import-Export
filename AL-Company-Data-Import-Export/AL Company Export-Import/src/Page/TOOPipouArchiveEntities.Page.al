page 51030 "TOO Pipou Archive Entities"
{
    ApplicationArea = All;
    Caption = 'Archive Companies', Comment = 'Sociétés de l''archive';
    Editable = false;
    PageType = List;
    SourceTable = "TOO Pipou Archive Entity";

    layout
    {
        area(Content)
        {
            repeater(Entities)
            {
                field("Entity ID"; Rec."Entity ID") { }
                field("Company Name"; Rec."Company Name") { }
                field("Total Records"; Rec."Total Records") { }
                field("Imported To Company"; Rec."Imported To Company") { }
                field("Imported At"; Rec."Imported At") { }
            }
        }
    }
}
