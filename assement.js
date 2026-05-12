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
    isLoading = false;
    currentStep = '1';

    connectedCallback() {
        this.addItem();
    }

    // -- Navigation --

    goToStep1() {
        this.isStep1 = true;
        this.isStep2 = false;
        this.currentStep = '1';
    }

    goToStep2() {
        this.isStep1 = false;
        this.isStep2 = true;
        this.currentStep = '2';
    }

    // -- Item Management --

    addItem() {
        this.items = [
            ...this.items,
            {
                id: Date.now(),
                productName: '',
                quantity: 1,
                price: 0,
                lineTotal: '0.00'
            }
        ];
    }

    removeItem(event) {
        const index = parseInt(event.target.dataset.index, 10);
        this.items = this.items.filter((_, i) => i !== index);
    }

    get canRemoveItem() {
        return this.items.length > 1;
    }

    handleChange(event) {
        const index = parseInt(event.target.dataset.index, 10);
        const field = event.target.dataset.field;
        const updated = [...this.items];

        if (field === 'quantity' || field === 'price') {
            updated[index][field] = parseFloat(event.target.value) || 0;
        } else {
            updated[index][field] = event.target.value;
        }

        const qty = parseFloat(updated[index].quantity) || 0;
        const price = parseFloat(updated[index].price) || 0;
        updated[index].lineTotal = (qty * price).toFixed(2);

        this.items = updated;
    }

    // -- Computed Properties --

    get totalAmount() {
        return this.items.reduce((total, item) => {
            return total + ((parseFloat(item.quantity) || 0) * (parseFloat(item.price) || 0));
        }, 0);
    }

    get formattedTotal() {
        return '\u20B9 ' + this.totalAmount.toFixed(2);
    }

    // -- Validation --

    validateItems() {
        const inputFields = this.template.querySelectorAll('lightning-input');
        let allValid = true;

        inputFields.forEach(field => {
            if (!field.reportValidity()) {
                allValid = false;
            }
        });

        if (!allValid) {
            this.showToast('Validation Error', 'Please fill in all required fields correctly.', 'warning');
            return false;
        }

        const hasEmptyProduct = this.items.some(item => !item.productName || item.productName.trim() === '');
        if (hasEmptyProduct) {
            this.showToast('Validation Error', 'Product Name cannot be empty.', 'warning');
            return false;
        }

        const hasInvalidQty = this.items.some(item => !item.quantity || item.quantity < 1);
        if (hasInvalidQty) {
            this.showToast('Validation Error', 'Quantity must be at least 1.', 'warning');
            return false;
        }

        return true;
    }

    // -- Save & PDF Download --

    handleSave() {
        if (!this.recordId) {
            this.showToast('Error', 'Record ID is missing. Open this component from an Opportunity record.', 'error');
            return;
        }

        if (this.items.length === 0) {
            this.showToast('Error', 'Please add at least one line item.', 'error');
            return;
        }

        if (!this.validateItems()) {
            return;
        }

        this.isLoading = true;

        const cleanItems = this.items.map(item => ({
            productName: item.productName,
            quantity: parseFloat(item.quantity) || 0,
            price: parseFloat(item.price) || 0
        }));

        saveInvoice({
            oppId: this.recordId,
            items: cleanItems,
            totalAmount: this.totalAmount
        })
        .then(invoiceId => {
            this.showToast('Success', 'Invoice saved successfully!', 'success');
            return generatePDF({ invoiceId: invoiceId })
                .then(base64Data => {
                    this.downloadPDF(base64Data, invoiceId);
                    this.navigateToRecord(invoiceId);
                })
                .catch(pdfError => {
                    console.error('PDF Generation Error:', JSON.stringify(pdfError));
                    this.showToast('Warning',
                        'Invoice saved but PDF generation failed: ' + this.extractErrorMessage(pdfError),
                        'warning'
                    );
                    this.navigateToRecord(invoiceId);
                });
        })
        .catch(error => {
            console.error('Save Error:', JSON.stringify(error));
            this.showToast('Error', this.extractErrorMessage(error), 'error');
        })
        .finally(() => {
            this.isLoading = false;
        });
    }

    downloadPDF(base64Data, invoiceId) {
        const byteCharacters = atob(base64Data);
        const byteNumbers = new Array(byteCharacters.length);
        for (let i = 0; i < byteCharacters.length; i++) {
            byteNumbers[i] = byteCharacters.charCodeAt(i);
        }
        const byteArray = new Uint8Array(byteNumbers);
        const blob = new Blob([byteArray], { type: 'application/pdf' });

        const url = window.URL.createObjectURL(blob);
        const link = document.createElement('a');
        link.href = url;
        link.download = 'Invoice_' + (invoiceId || 'download') + '.pdf';
        document.body.appendChild(link);
        link.click();
        document.body.removeChild(link);
        window.URL.revokeObjectURL(url);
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

    // -- Utilities --

    extractErrorMessage(error) {
        if (error.body && error.body.message) {
            return error.body.message;
        }
        if (error.message) {
            return error.message;
        }
        return 'An unexpected error occurred.';
    }

    showToast(title, message, variant) {
        this.dispatchEvent(
            new ShowToastEvent({ title, message, variant })
        );
    }
}