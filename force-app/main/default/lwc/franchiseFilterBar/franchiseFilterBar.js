import { LightningElement } from 'lwc';

const DEBOUNCE_MS = 350;
const ALL = '';

export default class FranchiseFilterBar extends LightningElement {
    searchTerm = '';
    region = ALL;
    format = ALL;
    status = ALL;
    searchTimer;

    regionOptions = [
        { label: 'All regions', value: ALL },
        { label: 'North', value: 'North' },
        { label: 'South', value: 'South' }
    ];
    formatOptions = [
        { label: 'All formats', value: ALL },
        { label: 'Flagship Store', value: 'Flagship Store' },
        { label: 'Express Kiosk', value: 'Express Kiosk' },
        { label: 'Cloud Kitchen', value: 'Cloud Kitchen' }
    ];
    statusOptions = [
        { label: 'All statuses', value: ALL },
        { label: 'Site Applied', value: 'Site Applied' },
        { label: 'Territory Approved', value: 'Territory Approved' },
        { label: 'Fit-Out', value: 'Fit-Out' },
        { label: 'Active', value: 'Active' },
        { label: 'Suspended', value: 'Suspended' },
        { label: 'Terminated', value: 'Terminated' }
    ];

    // Controller: translate what the user typed into a filter and send it up (never calls Apex itself)
    handleSearch(event) {
        const value = event.target.value;
        window.clearTimeout(this.searchTimer);
        this.searchTimer = window.setTimeout(() => {
            this.searchTerm = value;
            this.sendFilter();
        }, DEBOUNCE_MS);
    }

    handlePicklist(event) {
        this[event.target.name] = event.detail.value;
        this.sendFilter();
    }

    handleClear() {
        window.clearTimeout(this.searchTimer);
        this.searchTerm = '';
        this.region = ALL;
        this.format = ALL;
        this.status = ALL;
        this.sendFilter();
    }

    sendFilter() {
        this.dispatchEvent(
            new CustomEvent('filterchange', {
                detail: {
                    searchTerm: this.searchTerm,
                    region: this.region,
                    format: this.format,
                    status: this.status
                }
            })
        );
    }

    disconnectedCallback() {
        window.clearTimeout(this.searchTimer);
    }
}