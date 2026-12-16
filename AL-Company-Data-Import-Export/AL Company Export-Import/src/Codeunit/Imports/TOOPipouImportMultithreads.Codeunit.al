codeunit 51014 "TOO Pipou Import Multithreads"
{
    TableNo = "Job Queue Entry";

    trigger OnRun()
    var
        Archive: Record "TOO Pipou Archive";
    begin
        Archive.Get(Rec."Record ID to Process");
        MultiThreadImport(Archive, GuiAllowed and Runforeground);
    end;

    procedure SetRunForeground(SetForeGround: Boolean)
    begin
        // Set if the process run with modal dialog progression
        Runforeground := SetForeGround;
    end;


    var
        ImportData: Codeunit "TOO Pipou Import Data";
        PipouMgt: Codeunit "TOO Pipou Mgt.";
        ThreadHelper: Codeunit "TOO Pipou Threads Mgt.";
        Runforeground: Boolean;

    #region MultiThrd Imp
    procedure MultiThreadImport(var Archive: Record "TOO Pipou Archive"; Foreground: Boolean)
    var
        OtherArchive: Record "TOO Pipou Archive";
        Thread: Record "TOO Pipou Thread";
        AllThreadCompleted: Boolean;
        ErrorThrown: Boolean;
        StartDT: DateTime;
        GlobalProgress: Decimal;
        TotFileSize: Decimal;
        Win: Dialog;
        ElapsedTime: Duration;
        RemDuration: Duration;
        ArchTotalRecToImport: Integer;
        RecProceed: Integer;
        SessionID: Integer;
        ProgressMsg: Label 'Importing Data to company #1####\-\Elapsed time : #2########\ Estimated duration : #3#######\-\Global progression :\#4#########\Data (MB) : #5########\Records : #6######\-\#7######\-\#8######\-\#9######\-\#10######\-\#11######\-\#12######', Comment = 'Importation des données vers la société #1####\-\Temps écoulé : #2########\ Durée estimée : #3#######\-\Progression globale :\#4#########\Données (Mo) : #5########\Enregistrements : #6######\-\#7######\-\#8######\-\#9######\-\#10######\-\#11######\-\#12######';
        ErrorCallStack, ErrorMessage : Text;
        ThreadTxt: Text;
#if ONPREM
        NativeBridge: Codeunit "TOO Pipou Native Bridge";
#endif
    begin
#if ONPREM
        // SQL bulk : the native engine loads the application tables, the AL import below takes what is left
        // (system tables such as the tenant media, chunks the native run could not load)
        if Archive."Import Use SQL Bulk" then begin
            if NativeBridge.HasNativeTables(Archive) then
                NativeBridge.RunImport(Archive, Foreground);
            Archive.Get(Archive."Archive Name", Archive."Archive ID");
            if not HasPendingFiles(Archive) then
                exit;
            Archive."Process Status" := Archive."Process Status"::" ";
            Archive.Modify();
            Commit();
        end;
#endif
        ThreadHelper.CheckThreadsRunning();

        // Verify Archive
        Archive.TestField("Archive ID");
        Archive.TestField("Number of Threads");
        Archive.CalcFields("No. Tables");
        Archive.TestField("No. Tables");
        if Archive."Process Status" = Archive."Process Status"::"⌛ Importing" then
            Archive.TestField("Process Status", Archive."Process Status"::" ");
        Archive.TestField("Import Destination Company");
        if (Archive."Number of Threads" < 1) or (Archive."Number of Threads" > 6) then
            Error('The number of threads to run the process must be within 1-6 range.');

        ArchTotalRecToImport := CalcArchiveTotalRecToImport(Archive);

        // Reset other archive process state
        OtherArchive.SetFilter("Archive ID", '<>%1', Archive."Archive ID");
        OtherArchive.ModifyAll("Process Status", OtherArchive."Process Status"::" ");

        // Split tables ranges across threads
        ThreadHelper.CreateImportThreads(Archive);

        // Set state to importing
        Archive."Process Status" := Archive."Process Status"::"⌛ Importing";
        Archive."Process Started At" := CurrentDateTime;
        Archive."Size To Process (KB)" := ArchTotalRecToImport;
        Archive.Modify();
        Commit();

        if Archive."Number of Threads" = 1 then begin
            // Debug purpose - foreground run
            Win.Open('Importing...');
            Thread.Get(1);
            ImportData.Run(Thread);
            RecProceed := Thread."Total Rec. Proceed";
            TotFileSize := Thread."Files Size (KB)";
            Win.Close();
        end else begin
            Win.Open('Starting Threads...');
            // Start sessions
            Thread.Get(1);
            StartSession(SessionID, Codeunit::"TOO Pipou Import Data", CompanyName, Thread);
            if Archive."Number of Threads" > 1 then begin
                Thread.Get(2);
                StartSession(SessionID, Codeunit::"TOO Pipou Import Data", CompanyName, Thread);
            end;
            if Archive."Number of Threads" > 2 then begin
                Thread.Get(3);
                StartSession(SessionID, Codeunit::"TOO Pipou Import Data", CompanyName, Thread);
            end;
            if Archive."Number of Threads" > 3 then begin
                Thread.Get(4);
                StartSession(SessionID, Codeunit::"TOO Pipou Import Data", CompanyName, Thread);
            end;
            if Archive."Number of Threads" > 4 then begin
                Thread.Get(5);
                StartSession(SessionID, Codeunit::"TOO Pipou Import Data", CompanyName, Thread);
            end;
            if Archive."Number of Threads" > 5 then begin
                Thread.Get(6);
                StartSession(SessionID, Codeunit::"TOO Pipou Import Data", CompanyName, Thread);
            end;
            Win.Close();

            if not Foreground then
                exit;

            StartDT := CurrentDateTime;

            // Monitor thread until all data proceed
            Win.Open(ProgressMsg);
            Win.Update(1, Archive."Exported From Company");
            while (not AllThreadCompleted) do begin
                Sleep(900);

                AllThreadCompleted := true; // false if any thread not completed
                RecProceed := 0;
                TotFileSize := 0;

                // Thread 1 :
                ThreadTxt := ThreadHelper.UpdateThreadUIProgress(1, AllThreadCompleted, ErrorThrown, ErrorMessage, ErrorCallStack, RecProceed, TotFileSize, Archive);
                Win.Update(7, ThreadTxt);
                if ErrorThrown then
                    ThrowError(Archive, ErrorMessage, ErrorCallStack);
                // Thread 2 :
                if Archive."Number of Threads" > 1 then begin
                    ThreadTxt := ThreadHelper.UpdateThreadUIProgress(2, AllThreadCompleted, ErrorThrown, ErrorMessage, ErrorCallStack, RecProceed, TotFileSize, Archive);
                    Win.Update(8, ThreadTxt);
                    if ErrorThrown then
                        ThrowError(Archive, ErrorMessage, ErrorCallStack);
                end;
                // Thread 3 :
                if Archive."Number of Threads" > 2 then begin
                    ThreadTxt := ThreadHelper.UpdateThreadUIProgress(3, AllThreadCompleted, ErrorThrown, ErrorMessage, ErrorCallStack, RecProceed, TotFileSize, Archive);
                    Win.Update(9, ThreadTxt);
                    if ErrorThrown then
                        ThrowError(Archive, ErrorMessage, ErrorCallStack);
                end;
                // Thread 4 :
                if Archive."Number of Threads" > 3 then begin
                    ThreadTxt := ThreadHelper.UpdateThreadUIProgress(4, AllThreadCompleted, ErrorThrown, ErrorMessage, ErrorCallStack, RecProceed, TotFileSize, Archive);
                    Win.Update(10, ThreadTxt);
                    if ErrorThrown then
                        ThrowError(Archive, ErrorMessage, ErrorCallStack);
                end;
                // Thread 5 :
                if Archive."Number of Threads" > 4 then begin
                    ThreadTxt := ThreadHelper.UpdateThreadUIProgress(5, AllThreadCompleted, ErrorThrown, ErrorMessage, ErrorCallStack, RecProceed, TotFileSize, Archive);
                    Win.Update(11, ThreadTxt);
                    if ErrorThrown then
                        ThrowError(Archive, ErrorMessage, ErrorCallStack);
                end;
                // Thread 6 :
                if Archive."Number of Threads" > 5 then begin
                    ThreadTxt := ThreadHelper.UpdateThreadUIProgress(6, AllThreadCompleted, ErrorThrown, ErrorMessage, ErrorCallStack, RecProceed, TotFileSize, Archive);
                    Win.Update(12, ThreadTxt);
                    if ErrorThrown then
                        ThrowError(Archive, ErrorMessage, ErrorCallStack);
                end;

                // Global progression : in bytes of the decoded chunks (counted by the AL import), a table of long texts
                // or blobs weighs what it carries. Records when no weight is counted.
                Thread.Reset();
                Thread.SetRange("Archive ID", Archive."Archive ID");
                Thread.CalcSums("Weight Proceed", "Weight To Process", "Cost Proceed", "Cost To Process");
                if Thread."Weight To Process" > 0 then begin
                    GlobalProgress := Thread."Weight Proceed" / Thread."Weight To Process";
                    Win.Update(5, Format(Thread."Weight Proceed" div 1048576) + ' / ' + Format(Thread."Weight To Process" div 1048576));
                end else
                    if ArchTotalRecToImport > 0 then
                        GlobalProgress := RecProceed / ArchTotalRecToImport
                    else
                        GlobalProgress := 0;
                Win.Update(4, PipouMgt.ProgressBar(GlobalProgress));
                Win.Update(6, Format(RecProceed) + ' / ' + Format(Archive."Total Records"));

                // Elapsed time
                ElapsedTime := Round(CurrentDateTime - StartDT, 1000);
                Win.Update(2, ElapsedTime);
                // Estimate remaining (after 0.5% progress)
                if GlobalProgress >= 0.005 then begin
                    RemDuration := ThreadHelper.EstRemainingDuration(ElapsedTime, GlobalProgress, Thread."Cost Proceed", Thread."Cost To Process");
                    Win.Update(3, RemDuration);
                end;
            end;
        end;
        // Finished
    end;

    local procedure ThrowError(var Archive: Record "TOO Pipou Archive"; Msg: Text; CallStack: Text)
    var
        ActiveSession: Record "Active Session";
        Thread: Record "TOO Pipou Thread";
        ErrorWithStackErr: Label '%1\-\CallStack:\%2', Locked = true;
    begin
        // Kill all other threads
        Thread.SetRange("Archive ID", Archive."Archive ID");
        if Thread.FindSet() then
            repeat
                if (Thread."Session ID" <> 0) and (Thread.Status <> Thread.Status::"Completed ✅") then begin
                    ActiveSession.SetRange("Session ID", Thread."Session ID");
                    if not ActiveSession.IsEmpty then
                        StopSession(Thread."Session ID", 'Stopped by mutex error in another thread');
                end;
            until Thread.Next() = 0;
        // Stop the process and remove partially created archive (along with sub file and meta)
        Archive.Get(Archive."Archive Name", Archive."Archive ID");
        Archive."Process Status" := Archive."Process Status"::" ";
        Archive.Modify();
        Commit();
        Error(ErrorWithStackErr, Msg, CallStack);
    end;

#if ONPREM
    local procedure HasPendingFiles(var Archive: Record "TOO Pipou Archive"): Boolean
    var
        ArchiveFiles: Record "TOO Pipou Archive Files";
    begin
        ArchiveFiles.SetRange("Archive ID", Archive."Archive ID");
        ArchiveFiles.SetRange(Imported, false);
        ArchiveFiles.SetRange("Table Selected For Import", true);
        ArchiveFiles.SetFilter("Matched Table ID", '<>0');
        exit(not ArchiveFiles.IsEmpty());
    end;
#endif

    local procedure CalcArchiveTotalRecToImport(var Archive: Record "TOO Pipou Archive") TotalRec: Integer
    var
        ArchiveTable: Record "TOO Pipou Archive Tables";
    begin
        ArchiveTable.SetRange("Archive ID", Archive."Archive ID");
        ArchiveTable.SetRange("Select For Import", true);
        ArchiveTable.SetFilter("Matched Table ID", '<>0');
        ArchiveTable.SetFilter("Match Status", '<>%1', ArchiveTable."Match Status"::Missing);
        ArchiveTable.SetAutoCalcFields("Rem. Rec. To Import");
        // Exclude itself - security
        ArchiveTable.SetFilter("Table ID", '<>%1&<>%2&<>%3&<>%4&<>%5&<>%6', Database::"TOO Pipou Archive", Database::"TOO Pipou Archive Fields", Database::"TOO Pipou Archive Tables", Database::"TOO Pipou Archive Files", Database::"TOO Pipou Thread", Database::"TOO Temp Blob");
        if ArchiveTable.FindSet() then
            repeat
                TotalRec += ArchiveTable."Rem. Rec. To Import";
            until ArchiveTable.Next() = 0;
    end;
    #endregion
}