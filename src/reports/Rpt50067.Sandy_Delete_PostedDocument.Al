report 50067 "E3 Delete Posted Entries"
{
    Caption = 'Delete Customer & G/L Entries from Excel';
    ProcessingOnly = true;
    UsageCategory = Tasks;
    ApplicationArea = All;
    Permissions =
        tabledata "Cust. Ledger Entry" = d,
        tabledata "Detailed Cust. Ledg. Entry" = d,
        tabledata "G/L Entry" = d;

    dataset
    {
    }

    requestpage
    {
        layout
        {
            area(content)
            {
            }
        }
    }

    trigger OnPreReport()
    begin
        ImportAndDeleteEntries();
    end;

    var
        TempExcelBuffer: Record "Excel Buffer" temporary;
        TempNameValueBuffer: Record "Name/Value Buffer" temporary;
        InStream: InStream;
        FileName: Text;
        SheetName: Text;

    local procedure ImportAndDeleteEntries()
    var
        CustLedgEntry: Record "Cust. Ledger Entry";
        DetailedCustLedgEntry: Record "Detailed Cust. Ledg. Entry";
        GLEntry: Record "G/L Entry";
        RowNo: Integer;
        MaxRowNo: Integer;
        DocNo: Code[20];
        DeletedCustLedgCount: Integer;
        DeletedDetCustLedgCount: Integer;
        DeletedGLEntryCount: Integer;
    begin
        // 1. Upload Excel File
        if not UploadIntoStream('Select Excel File', '', 'Excel Files (*.xlsx)|*.xlsx', FileName, InStream) then
            exit;

        // 2. Get First Sheet Name (Cloud / SaaS Compatible)
        TempExcelBuffer.GetSheetsNameListFromStream(InStream, TempNameValueBuffer);
        if TempNameValueBuffer.FindFirst() then
            SheetName := TempNameValueBuffer.Value
        else
            Error('No sheets found in the selected Excel file.');

        // 3. Load Excel Data into Temporary Excel Buffer
        TempExcelBuffer.Reset();
        TempExcelBuffer.DeleteAll();
        TempExcelBuffer.OpenBookStream(InStream, SheetName);
        TempExcelBuffer.ReadSheet();

        // 4. Find Max Rows
        TempExcelBuffer.Reset();
        if TempExcelBuffer.FindLast() then
            MaxRowNo := TempExcelBuffer."Row No.";

        if MaxRowNo < 2 then
            Error('The selected Excel sheet does not contain any data rows.');

        // 5. Loop rows (skipping header at Row 1, Column A = Document No.)
        for RowNo := 2 to MaxRowNo do begin
            DocNo := CopyStr(DelChr(GetTextCellValue(RowNo, 1), '<>', ' '), 1, MaxStrLen(GLEntry."Document No."));

            if DocNo <> '' then begin
                // Delete Detailed Cust. Ledg. Entry records
                DetailedCustLedgEntry.Reset();
                DetailedCustLedgEntry.SetRange("Document No.", DocNo);
                if not DetailedCustLedgEntry.IsEmpty() then begin
                    DeletedDetCustLedgCount += DetailedCustLedgEntry.Count();
                    DetailedCustLedgEntry.DeleteAll(false);
                end;

                // Delete Cust. Ledger Entry records
                CustLedgEntry.Reset();
                CustLedgEntry.SetRange("Document No.", DocNo);
                if not CustLedgEntry.IsEmpty() then begin
                    DeletedCustLedgCount += CustLedgEntry.Count();
                    CustLedgEntry.DeleteAll(false);
                end;

                // Delete G/L Entry records
                GLEntry.Reset();
                GLEntry.SetRange("Document No.", DocNo);
                if not GLEntry.IsEmpty() then begin
                    DeletedGLEntryCount += GLEntry.Count();
                    GLEntry.DeleteAll(false);
                end;
            end;
        end;

        Message(
            'Deletion completed.\Cust. Ledger Entries deleted: %1\Detailed Cust. Ledg. Entries deleted: %2\G/L Entries deleted: %3',
            DeletedCustLedgCount,
            DeletedDetCustLedgCount,
            DeletedGLEntryCount);
    end;

    local procedure GetTextCellValue(RowNo: Integer; ColNo: Integer): Text
    begin
        if TempExcelBuffer.Get(RowNo, ColNo) then
            exit(TempExcelBuffer."Cell Value as Text");
        exit('');
    end;
}