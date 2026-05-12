import { LightningElement, api, track } from 'lwc';

import saveInvoice from '@salesforce/apex/InvoiceController.saveInvoice';

import generatePDF from '@salesforce/apex/InvoiceController.generatePDF';

import { ShowToastEvent } from 'lightning/platformShowToastEvent';

import { NavigationMixin } from 'lightning/navigation';

export default class InvoiceGenerator extends NavigationMixin(LightningElement) {

    @api recordId;

    @track items = [];

    isStep1 = true;

    isStep2 = false;

    connectedCallback() {

        this.addItem();

    }

    goToStep2() {

        this.isStep1 = false;

        this.isStep2 = true;

    }

    addItem() {

        this.items = [
            ...this.items,
            {
                id: Date.now(),
                productName: '',
                quantity: 1,
                price: 0
            }
        ];

    }

    handleChange(event) {

        const index = event.target.dataset.index;

        const field = event.target.dataset.field;

        this.items[index][field] = event.target.value;

        this.items = [...this.items];

    }

    get totalAmount() {

        return this.items.reduce((total, item) => {

            return total + (item.quantity * item.price);

        }, 0);

    }

    handleSave() {

        if (!this.recordId) {
            this.showToast('Error', 'Record ID is missing', 'error');
            return;
        }

        if (this.items.length === 0) {
            this.showToast('Error', 'Please add at least one item', 'error');
            return;
        }

        saveInvoice({
            oppId: this.recordId,
            items: this.items,
            totalAmount: this.totalAmount
        })

        .then(invoiceId => {

            this.showToast(
                'Success',
                'Invoice Created Successfully',
                'success'
            );

            return generatePDF({
                invoiceId: invoiceId
            })

            .then(base64Data => {

                try {
                    this.downloadPDF(base64Data);
                    this.navigateToRecord(invoiceId);
                } catch (err) {
                    console.error('Error in PDF download or navigation:', err);
                    this.showToast('Error', 'Failed to download PDF or navigate', 'error');
                }

            })
            .catch(pdfError => {
                console.log('PDF Generation Error:', JSON.stringify(pdfError));
                let message = 'Failed to generate PDF';
                if(pdfError.body && pdfError.body.message) {
                    message = pdfError.body.message;
                } else if(pdfError.message) {
                    message = pdfError.message;
                }
                this.showToast('Error', message, 'error');
            });

        })

        .catch(error => {

    console.log('FULL ERROR');

    console.log(JSON.stringify(error));

    let message = 'Unknown Error';

    if(error.body && error.body.message) {

        message = error.body.message;

    } else if(error.message) {

        message = error.message;

    }

    this.showToast(
        'Error',
        message,
        'error'
    );

});

    }

    downloadPDF(base64Data) {

        const link = document.createElement('a');

        link.href =
            'data:application/pdf;base64,' + base64Data;

        link.download = 'Invoice.pdf';

        link.click();

    }

    navigateToRecord(recordId) {

        this[NavigationMixin.Navigate]({

            type: 'standard__recordPage',

            attributes: {

                recordId: recordId,

                actionName: 'view'

            }

        });

    }

    showToast(title, message, variant) {

        this.dispatchEvent(

            new ShowToastEvent({
                title,
                message,
                variant
            })

        );

    }

}