table 51021 "TOO Pipou Archive Entity"
{
    // CARC entity (CARC.md §3.1) : one Business Central company of an archive. Entity 0 = shared tables, never listed.
    // Also used as a temporary list of selectable companies by the export assistant.
    Caption = 'Pipou Archive Company', Comment = 'Société d''archive Pipou';
    DataClassification = SystemMetadata;
    DataPerCompany = false;
    DrillDownPageId = "TOO Pipou Archive Entities";
    LookupPageId = "TOO Pipou Archive Entities";

    fields
    {
        field(1; "Archive ID"; Guid) {
            ToolTip = 'Specifies the archive to which this entity belongs.', Comment = 'Spécifie l''archive à laquelle appartient cette entité.';
        }
        field(10; "Entity ID"; Integer)
        {
            Caption = 'Entity ID', Comment = 'N° entité';
            ToolTip = 'Specifies the number that identifies the exported company within the archive.', Comment = 'Spécifie le numéro qui identifie la société exportée dans l''archive.';
        }
        field(20; "Company Name"; Text[30])
        {
            Caption = 'Company Name', Comment = 'Nom société';
            ToolTip = 'Shows the name of the company that was exported as this entity of the archive.', Comment = 'Affiche le nom de la société qui a été exportée sous forme de cette entité de l''archive.';
        }
        field(30; Selected; Boolean)
        {
            Caption = 'Export', Comment = 'Exporter';
            ToolTip = 'Specifies whether the data of this company is exported.', Comment = 'Spécifie si les données de cette société sont exportées.';
        }
        field(40; "Total Records"; Integer)
        {
            // Rows of the per-company tables (entity runs of the chunks), shared tables excluded (entity 0)
            Caption = 'Total Records', Comment = 'Nombre d''enregistrements';
            ToolTip = 'Shows the total number of records exported for this entity across all tables of the archive.', Comment = 'Affiche le nombre total d''enregistrements exportés pour cette entité dans toutes les tables de l''archive.';
            Editable = false;
        }
        field(50; "Imported To Company"; Text[30])
        {
            Caption = 'Imported To', Comment = 'Importée dans';
            ToolTip = 'Shows the name of the company into which this entity was imported.', Comment = 'Affiche le nom de la société dans laquelle cette entité a été importée.';
            Editable = false;
        }
        field(60; "Imported At"; DateTime)
        {
            Caption = 'Imported At', Comment = 'Importée le';
            ToolTip = 'Shows the date and time at which this entity was imported into a company.', Comment = 'Affiche la date et l''heure auxquelles cette entité a été importée dans une société.';
            Editable = false;
        }
    }

    keys
    {
        key(Key1; "Archive ID", "Entity ID")
        {
            Clustered = true;
        }
    }

    fieldgroups
    {
        fieldgroup(DropDown; "Entity ID", "Company Name") { }
    }

    /// <summary>"Total Records" of every entity of the archive, summed from the entity runs of its chunks.</summary>
    procedure UpdateTotalRecords(ArchiveID: Guid)
    var
        ArchFile: Record "TOO Pipou Archive Files";
        Entity: Record "TOO Pipou Archive Entity";
        Totals: Dictionary of [Integer, Integer];
        Part: Text;
        EntityID: Integer;
        Rows: Integer;
        Sep: Integer;
    begin
        // ponytail: stored, not a FlowField : a chunk carries its rows as "id:rows;id:rows" text, nothing to sum on
        ArchFile.SetRange("Archive ID", ArchiveID);
        ArchFile.SetLoadFields("Entity Runs");
        if ArchFile.FindSet() then
            repeat
                foreach Part in ArchFile."Entity Runs".Split(';') do begin
                    Sep := StrPos(Part, ':');
                    if Sep > 1 then
                        if Evaluate(EntityID, CopyStr(Part, 1, Sep - 1)) and Evaluate(Rows, CopyStr(Part, Sep + 1)) then
                            if Totals.ContainsKey(EntityID) then
                                Totals.Set(EntityID, Totals.Get(EntityID) + Rows)
                            else
                                Totals.Add(EntityID, Rows);
                end;
            until ArchFile.Next() = 0;

        Entity.SetRange("Archive ID", ArchiveID);
        if Entity.FindSet(true) then
            repeat
                Entity."Total Records" := 0;
                if Totals.Get(Entity."Entity ID", Rows) then
                    Entity."Total Records" := Rows;
                Entity.Modify();
            until Entity.Next() = 0;
    end;

    /// <summary>Stamps the entity just imported by the archive's import run with its destination company.</summary>
    procedure MarkImported(var Archive: Record "TOO Pipou Archive")
    var
        Entity: Record "TOO Pipou Archive Entity";
    begin
        if not Entity.Get(Archive."Archive ID", Archive."Import Entity ID") then
            exit;
        Entity."Imported To Company" := Archive."Import Destination Company";
        Entity."Imported At" := CurrentDateTime();
        Entity.Modify();
    end;
}
