public with sharing class InvoiceController {

    @AuraEnabled

    public static Id saveInvoice(

        Id oppId,

        List<Map<String, Object>> items,

        Decimal totalAmount

    ) {

        Invoice__c invoiceRecord = new Invoice__c(

            Opportunity__c = oppId,

            Total_Amount__c = totalAmount

        );

        insert invoiceRecord;

        List<Invoice_Line__c> lineList =
            new List<Invoice_Line__c>();

        for (Map<String, Object> item : items) {

            Invoice_Line__c line =
                new Invoice_Line__c();

            line.Invoice__c = invoiceRecord.Id;

            line.Product_Name__c =
                String.valueOf(item.get('productName'));

            line.Quantity__c =
                Decimal.valueOf(
                    String.valueOf(item.get('quantity'))
                );

            line.Price__c =
                Decimal.valueOf(
                    String.valueOf(item.get('price'))
                );

            lineList.add(line);

        }

        insert lineList;

        return invoiceRecord.Id;

    }

    @AuraEnabled

    public static String generatePDF(Id invoiceId) {

        String content =
            'Invoice Generated Successfully : '
            + invoiceId;

        Blob pdfBlob =
            Blob.valueOf(content);

        return EncodingUtil.base64Encode(pdfBlob);

    }

}