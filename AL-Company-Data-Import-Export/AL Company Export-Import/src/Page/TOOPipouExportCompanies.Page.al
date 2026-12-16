page 51031 "TOO Pipou Export Companies"
{
    // Companies offered by the export assistant : one tick box each, every ticked company becomes a CARC entity
    ApplicationArea = All;
    Caption = 'Companies', Comment = 'Sociétés';
    DeleteAllowed = false;
    InsertAllowed = false;
    PageType = ListPart;
    SourceTable = "TOO Pipou Archive Entity";
    SourceTableTemporary = true;

    layout
    {
        area(Content)
        {
            repeater(Companies)
            {
                field(Selected; Rec.Selected)
                {
                }
                field("Company Name"; Rec."Company Name")
                {
                    Editable = false;
                }
            }
        }
    }

    /// <summary>Every company of the database, the current one ticked.</summary>
    procedure LoadCompanies()
    var
        Company: Record Company;
    begin
        Rec.Reset();
        Rec.DeleteAll();
        if Company.FindSet() then
            repeat
                Rec.Init();
                Rec."Entity ID" += 1;
                Rec."Company Name" := Company.Name;
                Rec.Selected := Company.Name = CompanyName();
                Rec.Insert();
            until Company.Next() = 0;
        if Rec.FindFirst() then;
    end;

    /// <summary>Ticked companies, in list order.</summary>
    procedure GetSelected(var SelectedCompanies: List of [Text])
    begin
        Clear(SelectedCompanies);
        Rec.Reset();
        Rec.SetRange(Selected, true);
        if Rec.FindSet() then
            repeat
                SelectedCompanies.Add(Rec."Company Name");
            until Rec.Next() = 0;
        Rec.SetRange(Selected);
    end;
}
