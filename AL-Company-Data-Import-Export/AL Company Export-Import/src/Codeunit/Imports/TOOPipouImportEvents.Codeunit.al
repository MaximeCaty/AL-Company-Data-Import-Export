codeunit 51007 "TOO Pipou Import Events"
{
    // This codeunit is subscribed manualy during data-import via AL
    // it aim to ignore insert events to let the raw data be imported without logic process
    // add your own subscriber here as wanted

    EventSubscriberInstance = Manual;
    SingleInstance = true;

    var
        ApiUpdateRefFields: Codeunit "API - Update Referenced Fields";
        DisableAggregateUpdate: Codeunit "Disable Aggregate Table Update";
        CurrentTableNo: Integer;
        ApiRefFieldsWasBound: Boolean;
        AggregateUpdateBound: Boolean;

    procedure SetCurrentTableNo(TableNo: Integer)
    begin
        CurrentTableNo := TableNo;
    end;

    /// <summary>
    /// Standard subscribers that still run on Insert(false) and cannot be answered by an IsHandled event, switched off
    /// for the session during the import (measured 2026-11-27, Purch. Rcpt. Line : one SELECT of the header per row) :
    /// - "API - Update Referenced Fields" (manual, single instance : this variable is the session's instance) rewrites the
    ///   referenced IDs (Document Id, Customer Id...) on every insert from a lookup in the CURRENT company, not the
    ///   destination one : the archive already holds the right values ;
    /// - the API aggregate tables (Sales Invoice Entity Aggregate...) : "Disable Aggregate Table Update" bound with all
    ///   records disabled.
    /// </summary>
    procedure SuspendStandardSubscribers()
    begin
        ApiRefFieldsWasBound := UnbindSubscription(ApiUpdateRefFields);
        DisableAggregateUpdate.SetDisableAllRecords(true);
        AggregateUpdateBound := BindSubscription(DisableAggregateUpdate);
    end;

    /// <summary>Back to the state found by SuspendStandardSubscribers (a single thread import runs in the user's session).</summary>
    procedure ResumeStandardSubscribers()
    begin
        if AggregateUpdateBound then
            if UnbindSubscription(DisableAggregateUpdate) then;
        AggregateUpdateBound := false;
        if ApiRefFieldsWasBound then
            if BindSubscription(ApiUpdateRefFields) then;
        ApiRefFieldsWasBound := false;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Change Log Management", OnBeforeLogInsertion, '', false, false)]
    local procedure OnBeforeLogInsertion(var RecRef: RecordRef)
    begin
        if RecRef.RecordId.TableNo = CurrentTableNo then begin
            // Change it to empty temp record to stop change log
            RecRef.Close();
            RecRef.Open(CurrentTableNo, true);
        end;
    end;

    #region Ignore CRM Ev & API Web hook notif
    [EventSubscriber(ObjectType::Codeunit, Codeunit::GlobalTriggerManagement, OnBeforeOnDatabaseInsert, '', false, false)]
    local procedure OnBeforeOnDatabaseInsert(var IsHandled: Boolean)
    begin
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Contact Business Relation", OnInsertOnBeforeFindByContact, '', false, false)]
    local procedure ContactOnInsertOnBeforeFindByContact(var IsHandled: Boolean)
    begin
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Contact Business Relation", OnInsertOnBeforeFindByRelation, '', false, false)]
    local procedure ContactOnInsertOnBeforeFindByRelation(var IsHandled: Boolean)
    begin
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::Customer, OnBeforeCreateNewCustomer, '', false, false)]
    local procedure CustomerOnBeforeCreateLink(var IsHandled: Boolean)
    begin
        IsHandled := true;
    end;
    #endregion

    [EventSubscriber(ObjectType::Table, Database::Vendor, OnBeforeCreateNewVendor, '', false, false)]
    local procedure VendorOnBeforeCreateLink(var IsHandled: Boolean)
    begin
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::Customer, OnBeforeInsert, '', false, false)]
    local procedure CustomerOnBeforeInsert(var IsHandled: Boolean)
    begin
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::Vendor, OnBeforeOnInsert, '', false, false)]
    local procedure VendorOnBeforeOnInsert(var IsHandled: Boolean)
    begin
        IsHandled := true;
    end;
}