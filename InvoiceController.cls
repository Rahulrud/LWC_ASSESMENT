public with sharing class InvoiceController {

    @AuraEnabled
    public static Id saveInvoice(
        Id oppId,
        List<Map<String, Object>> items,
        Decimal totalAmount
    ) {
        if (oppId == null) {
            throw new AuraHandledException('Opportunity ID is required.');
        }
        if (items == null || items.isEmpty()) {
            throw new AuraHandledException('At least one line item is required.');
        }

        Invoice__c invoiceRecord = new Invoice__c(
            Opportunity__c = oppId,
            Total_Amount__c = totalAmount
        );
        insert invoiceRecord;

        List<Invoice_Line__c> lineList = new List<Invoice_Line__c>();

        for (Map<String, Object> item : items) {
            String productName = String.valueOf(item.get('productName'));
            if (String.isBlank(productName)) {
                throw new AuraHandledException('Product Name cannot be empty.');
            }

            Invoice_Line__c line = new Invoice_Line__c();
            line.Invoice__c = invoiceRecord.Id;
            line.Product_Name__c = productName;
            line.Quantity__c = Decimal.valueOf(String.valueOf(item.get('quantity')));
            line.Price__c = Decimal.valueOf(String.valueOf(item.get('price')));
            lineList.add(line);
        }

        insert lineList;
        return invoiceRecord.Id;
    }

    @AuraEnabled
    public static String generatePDF(Id invoiceId) {
        Invoice__c invoice = [
            SELECT Id, Name, Total_Amount__c, CreatedDate,
                   Opportunity__r.Name, Opportunity__r.StageName, Opportunity__r.CloseDate,
                   Opportunity__r.Account.Name
            FROM Invoice__c
            WHERE Id = :invoiceId
            LIMIT 1
        ];

        List<Invoice_Line__c> lineItems = [
            SELECT Product_Name__c, Quantity__c, Price__c
            FROM Invoice_Line__c
            WHERE Invoice__c = :invoiceId
            ORDER BY CreatedDate ASC
        ];

        String html = buildPdfHtml(invoice, lineItems);
        Blob pdfBlob = Blob.toPdf(html);

        ContentVersion cv = new ContentVersion();
        cv.Title = 'Invoice_' + invoice.Name;
        cv.PathOnClient = 'Invoice_' + invoice.Name + '.pdf';
        cv.VersionData = pdfBlob;
        cv.FirstPublishLocationId = invoiceId;
        insert cv;

        return EncodingUtil.base64Encode(pdfBlob);
    }

    private static String buildPdfHtml(Invoice__c invoice, List<Invoice_Line__c> lineItems) {
        String oppName = invoice.Opportunity__r.Name != null ? invoice.Opportunity__r.Name : 'N/A';
        String stageName = invoice.Opportunity__r.StageName != null ? invoice.Opportunity__r.StageName : 'N/A';
        String closeDate = invoice.Opportunity__r.CloseDate != null
            ? String.valueOf(invoice.Opportunity__r.CloseDate) : 'N/A';
        String accountName = invoice.Opportunity__r.Account.Name != null
            ? invoice.Opportunity__r.Account.Name : 'N/A';
        String invoiceDate = invoice.CreatedDate != null
            ? invoice.CreatedDate.format('dd-MM-yyyy') : 'N/A';

        String html = '';
        html += '<html><head><style>';
        html += 'body { font-family: Arial, sans-serif; margin: 40px; color: #333; }';
        html += '.header { text-align: center; border-bottom: 3px solid #0070d2; padding-bottom: 15px; margin-bottom: 30px; }';
        html += '.header h1 { color: #0070d2; margin: 0; font-size: 28px; }';
        html += '.header p { color: #666; margin: 5px 0 0; font-size: 14px; }';
        html += '.info-section { display: flex; margin-bottom: 25px; }';
        html += '.info-box { width: 50%; }';
        html += '.info-box h3 { color: #0070d2; font-size: 14px; margin-bottom: 8px; text-transform: uppercase; }';
        html += '.info-box p { margin: 4px 0; font-size: 13px; }';
        html += 'table { width: 100%; border-collapse: collapse; margin-top: 20px; }';
        html += 'th { background-color: #0070d2; color: #fff; padding: 10px 12px; text-align: left; font-size: 13px; }';
        html += 'td { padding: 10px 12px; border-bottom: 1px solid #e0e0e0; font-size: 13px; }';
        html += 'tr:nth-child(even) { background-color: #f9f9f9; }';
        html += '.total-row { background-color: #f0f7ff !important; font-weight: bold; font-size: 15px; }';
        html += '.total-row td { border-top: 2px solid #0070d2; padding-top: 12px; }';
        html += '.footer { text-align: center; margin-top: 40px; padding-top: 15px; border-top: 1px solid #e0e0e0; color: #999; font-size: 11px; }';
        html += '</style></head><body>';

        html += '<div class="header">';
        html += '<h1>INVOICE</h1>';
        html += '<p>' + String.valueOf(invoice.Name) + '</p>';
        html += '</div>';

        html += '<table style="width:100%; margin-bottom:25px; border:none;">';
        html += '<tr><td style="border:none; width:50%; vertical-align:top; padding:0;">';
        html += '<h3 style="color:#0070d2; font-size:14px; margin-bottom:8px;">OPPORTUNITY DETAILS</h3>';
        html += '<p style="margin:4px 0; font-size:13px;"><strong>Name:</strong> ' + oppName + '</p>';
        html += '<p style="margin:4px 0; font-size:13px;"><strong>Account:</strong> ' + accountName + '</p>';
        html += '<p style="margin:4px 0; font-size:13px;"><strong>Stage:</strong> ' + stageName + '</p>';
        html += '</td><td style="border:none; width:50%; vertical-align:top; padding:0; text-align:right;">';
        html += '<h3 style="color:#0070d2; font-size:14px; margin-bottom:8px;">INVOICE INFO</h3>';
        html += '<p style="margin:4px 0; font-size:13px;"><strong>Date:</strong> ' + invoiceDate + '</p>';
        html += '<p style="margin:4px 0; font-size:13px;"><strong>Close Date:</strong> ' + closeDate + '</p>';
        html += '</td></tr></table>';

        html += '<table>';
        html += '<tr><th style="width:10%;">#</th><th style="width:35%;">Product Name</th>';
        html += '<th style="width:15%; text-align:right;">Qty</th>';
        html += '<th style="width:20%; text-align:right;">Unit Price (₹)</th>';
        html += '<th style="width:20%; text-align:right;">Amount (₹)</th></tr>';

        Integer rowNum = 1;
        Decimal grandTotal = 0;
        for (Invoice_Line__c line : lineItems) {
            Decimal lineTotal = (line.Quantity__c != null ? line.Quantity__c : 0)
                * (line.Price__c != null ? line.Price__c : 0);
            grandTotal += lineTotal;

            html += '<tr>';
            html += '<td>' + rowNum + '</td>';
            html += '<td>' + (line.Product_Name__c != null ? line.Product_Name__c : '') + '</td>';
            html += '<td style="text-align:right;">' + (line.Quantity__c != null ? String.valueOf(line.Quantity__c.setScale(0)) : '0') + '</td>';
            html += '<td style="text-align:right;">' + (line.Price__c != null ? String.valueOf(line.Price__c.setScale(2)) : '0.00') + '</td>';
            html += '<td style="text-align:right;">' + lineTotal.setScale(2) + '</td>';
            html += '</tr>';
            rowNum++;
        }

        html += '<tr class="total-row">';
        html += '<td colspan="4" style="text-align:right;">Grand Total</td>';
        html += '<td style="text-align:right;">₹ ' + grandTotal.setScale(2) + '</td>';
        html += '</tr>';
        html += '</table>';

        html += '<div class="footer">';
        html += '<p>This is a system-generated invoice. Thank you for your business!</p>';
        html += '</div>';

        html += '</body></html>';
        return html;
    }
}