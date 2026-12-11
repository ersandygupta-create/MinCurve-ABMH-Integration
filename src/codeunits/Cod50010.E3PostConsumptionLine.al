codeunit 50010 "E3 Post Consumption Line"
{
    TableNo = "E3 HIS Consumption Entries";

    trigger OnRun()
    begin
        PostDocument(Rec);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    local procedure PostDocument(SourceEntry: Record "E3 HIS Consumption Entries")
    var
        DocumentEntry: Record "E3 HIS Consumption Entries";
        IntegrationSetup: Record "E3 HIS Integartion Setup";
        MissingIntegrationSetupErr: Label 'HIS Integration Setup is missing.';
    begin
        if not IntegrationSetup.Get() then
            Error(MissingIntegrationSetupErr);
        IntegrationSetup.TestField("Integration Enabled", true);
        IntegrationSetup.TestField("Consumption Creation Enabled", true);

        SetPendingDocumentFilter(DocumentEntry, SourceEntry);
        if DocumentEntry.FindSet(true) then
            repeat
                ProcessLine(DocumentEntry);
            until DocumentEntry.Next() = 0;
    end;

    internal procedure SetPendingDocumentFilter(var DocumentEntry: Record "E3 HIS Consumption Entries"; SourceEntry: Record "E3 HIS Consumption Entries")
    begin
        DocumentEntry.Reset();
        DocumentEntry.SetRange("General Entries Created", false);
        if SourceEntry."Document No." = '' then begin
            DocumentEntry.SetRange("Entry No.", SourceEntry."Entry No.");
            exit;
        end;

        DocumentEntry.SetRange("Document Type", SourceEntry."Document Type");
        DocumentEntry.SetRange("Document No.", SourceEntry."Document No.");
    end;

    local procedure ProcessLine(var HISConsumptionEntry: Record "E3 HIS Consumption Entries")
    var
        GenJournalLine: Record "Gen. Journal Line";
        GenJnlPostLine: Codeunit "Gen. Jnl.-Post Line";
        PostingDateErr: Label 'Entry %1: posting date %2 is outside the allowed consumption date setup (50009).';
        NoLedgerEntryErr: Label 'No ledger entry was posted for consumption entry %1.';
    begin
        HISConsumptionEntry.TestField("Document No.");
        HISConsumptionEntry.TestField("Posting Date");
        if ConsHISDocumentDateValidation(HISConsumptionEntry) then
            Error(PostingDateErr, HISConsumptionEntry."Entry No.", HISConsumptionEntry."Posting Date");

        GenJournalLine.Init();
        GenJournalLine.Validate("Document Type", HISConsumptionEntry."Document Type");
        GenJournalLine.Validate("Document No.", HISConsumptionEntry."Document No.");
        GenJournalLine.Validate("Posting Date", HISConsumptionEntry."Posting Date");
        GenJournalLine.Validate("Account Type", GenJournalLine."Account Type"::"G/L Account");
        GenJournalLine.Validate("Account No.", GetMappedAccount(HISConsumptionEntry, Enum::"E3 HIS Item Map. Entry Type"::Consumption));
        GenJournalLine.Validate(Amount, HISConsumptionEntry.Amount);
        GenJournalLine.Validate("Bal. Account Type", GenJournalLine."Bal. Account Type"::"G/L Account");
        GenJournalLine.Validate("Bal. Account No.", GetMappedAccount(HISConsumptionEntry, Enum::"E3 HIS Item Map. Entry Type"::"Purchase Order"));

        if HISConsumptionEntry."Shortcut Dimension 1 Code" <> '' then begin
            GenJournalLine.VALIDATE("Location Code", HISConsumptionEntry."Shortcut Dimension 1 Code");
            GenJournalLine.VALIDATE("Shortcut Dimension 1 Code", HISConsumptionEntry."Shortcut Dimension 1 Code");
        end;

        if HISConsumptionEntry."Shortcut Dimension 2 Code" <> '' then
            GenJournalLine.Validate("Shortcut Dimension 2 Code", GetMappedDimension(HISConsumptionEntry."Shortcut Dimension 2 Code"));

        GenJournalLine.VALIDATE("External Document No.", HISConsumptionEntry."External Document No.");
        GenJournalLine."E3 Narration" := COPYSTR(HISConsumptionEntry."Line Narration", 1, 50);
        GenJournalLine."E3 HIS Module" := HISConsumptionEntry."HIS Module";
        GenJournalLine."E3 HIS Document Type" := COPYSTR(HISConsumptionEntry."HIS Document Type", 1, 60);
        GenJournalLine."E3 Sub Group Code" := HISConsumptionEntry."Sub Group";
        GenJournalLine."E3 Receipt No." := COPYSTR(HISConsumptionEntry."Receipt No.", 1, 20);
        GenJournalLine."E3 UHID" := HISConsumptionEntry.UHID;
        GenJournalLine."E3 Validation Key" := HISConsumptionEntry."Validation HIS Key";
        GenJournalLine."E3 Store Code" := HISConsumptionEntry."Store Code";
        GenJournalLine."E3 Patient Name" := HISConsumptionEntry."Patient Name";
        GenJournalLine."E3 Transaction Type" := HISConsumptionEntry.TRANSACTION_TYPE;
        GenJournalLine."E3 Speciality" := HISConsumptionEntry.Speciality;
        if GenJnlPostLine.RunWithCheck(GenJournalLine) = 0 then
            Error(NoLedgerEntryErr, HISConsumptionEntry."Entry No.");

        HISConsumptionEntry."Created By" := UserId();
        HISConsumptionEntry."Created Date Time" := CurrentDateTime();
        HISConsumptionEntry."General Entries Created" := true;
        HISConsumptionEntry."Error Description" := '';
        HISConsumptionEntry.Modify();
    end;

    local procedure GetMappedAccount(HISConsumptionEntry: Record "E3 HIS Consumption Entries"; MappingType: Enum "E3 HIS Item Map. Entry Type"): Code[20]
    var
        ItemMapping: Record "E3 HIS Item Mapping";
        MissingMappingErr: Label 'Entry %1: %2 G/L mapping is missing for item category %3.';
    begin
        ItemMapping.SetRange("Entry Type", MappingType);
        ItemMapping.SetRange("Item Category Code", HISConsumptionEntry."Item Category Code");
        if not ItemMapping.FindFirst() then
            Error(MissingMappingErr, HISConsumptionEntry."Entry No.", MappingType, HISConsumptionEntry."Item Category Code");

        ItemMapping.TestField("G/L Account No.");
        exit(ItemMapping."G/L Account No.");
    end;

    local procedure GetMappedDimension(HISCCode: Code[20]): Code[20]
    var
        LGeneralLedgerSetup: Record "General Ledger Setup";
        DimensionMapping: Record "E3 HIS GL Accounts Mapping";
        MissingDimensionMappingErr: Label 'Dimension mapping is missing for HIS code %1 and dimension %2.';
    begin
        if HISCCode = '' then
            exit('');

        LGeneralLedgerSetup.Get();

        DimensionMapping.Reset();
        DimensionMapping.SetRange(Type, DimensionMapping.Type::Dimension);
        DimensionMapping.SetRange("Dimension Code", LGeneralLedgerSetup."Global Dimension 2 Code");
        DimensionMapping.SetRange("HIS Code", HISCCode);
        if not DimensionMapping.FindFirst() then
            Error(MissingDimensionMappingErr, HISCCode, LGeneralLedgerSetup."Global Dimension 2 Code");

        DimensionMapping.TestField("Department Code");
        exit(DimensionMapping."Department Code");
    end;

    procedure ConsHISDocumentDateValidation(HISConsumptionEntry: Record "E3 HIS Consumption Entries"): Boolean
    var
        AllowPostingDate: Record "HIS Allow Posting Date";
    begin
        AllowPostingDate.SetRange("Code Unit Name", '50009');
        AllowPostingDate.SetFilter("From Date", '<=%1', HISConsumptionEntry."Posting Date");
        AllowPostingDate.SetFilter("To Date", '>=%1', HISConsumptionEntry."Posting Date");
        exit(AllowPostingDate.IsEmpty());
    end;
}
