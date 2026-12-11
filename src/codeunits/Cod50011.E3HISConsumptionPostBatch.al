codeunit 50011 "E3 HIS Consumption Post Batch"
{
    TableNo = "Job Queue Entry";

    trigger OnRun()
    begin
        ProcessData();
    end;

    local procedure ProcessData()
    var
        ConsumptionEntry: Record "E3 HIS Consumption Entries";
        PreviousDocument: Record "E3 HIS Consumption Entries";
    begin
        ConsumptionEntry.SetCurrentKey("Document Type", "Document No.");
        ConsumptionEntry.SetRange("General Entries Created", false);
        if ConsumptionEntry.FindSet() then
            repeat
                if (ConsumptionEntry."Document No." = '') or
                   (ConsumptionEntry."Document No." <> PreviousDocument."Document No.") or
                   (ConsumptionEntry."Document Type" <> PreviousDocument."Document Type")
                then begin
                    PreviousDocument := ConsumptionEntry;
                    PostDocument(ConsumptionEntry);
                end;
            until ConsumptionEntry.Next() = 0;
    end;

    local procedure PostDocument(SourceEntry: Record "E3 HIS Consumption Entries")
    var
        FailedEntry: Record "E3 HIS Consumption Entries";
        PostConsumptionDocument: Codeunit "E3 Post Consumption Line";
        PostingError: Text;
        UnknownPostingErr: Label 'An unknown error occurred while posting the consumption document.';
    begin
        // A Boolean Codeunit.Run isolates posting for this document.
        Commit();
        ClearLastError();
        if PostConsumptionDocument.Run(SourceEntry) then
            exit;

        PostingError := GetLastErrorText();
        if PostingError = '' then
            PostingError := UnknownPostingErr;

        PostConsumptionDocument.SetPendingDocumentFilter(FailedEntry, SourceEntry);
        if FailedEntry.FindSet(true) then
            repeat
                FailedEntry."Error Description" := CopyStr(PostingError, 1, MaxStrLen(FailedEntry."Error Description"));
                FailedEntry.Modify();
            until FailedEntry.Next() = 0;

        Commit();
    end;
}
