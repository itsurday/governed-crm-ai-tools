import { createElement } from 'lwc';
import AiProposalInbox from 'c/aiProposalInbox';
import listMyPending from '@salesforce/apex/AiProposalService.listMyPending';
import confirmProposal from '@salesforce/apex/AiProposalService.confirm';
import rejectProposal from '@salesforce/apex/AiProposalService.reject';
const ShowToastEventName = 'lightning__showtoast';
import { refreshApex } from '@salesforce/apex';

jest.mock(
    '@salesforce/apex/AiProposalService.listMyPending',
    () => {
        const { createApexTestWireAdapter: create } = require('@salesforce/sfdx-lwc-jest');
        return { default: create(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/AiProposalService.confirm', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiProposalService.reject', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex', () => ({ refreshApex: jest.fn(() => Promise.resolve()) }), { virtual: true });

const PROPOSAL = {
    Id: 'a01000000000001AAA',
    Type__c: 'FieldUpdate',
    Target_Id__c: '006000000000001AAA',
    Field__c: 'StageName',
    Old_Value__c: 'Prospecting',
    New_Value__c: 'Negotiation',
    Reason__c: 'Customer asked for a quote',
    CreatedDate: '2026-12-10T10:00:00.000Z',
    Expires_At__c: '2026-12-17T10:00:00.000Z'
};

const flush = () => Promise.resolve().then(() => Promise.resolve()).then(() => Promise.resolve());

async function mount(rows) {
    const el = createElement('c-ai-proposal-inbox', { is: AiProposalInbox });
    document.body.appendChild(el);
    listMyPending.emit(rows);
    await flush();
    return el;
}

function lastToast(handler) {
    return handler.mock.calls[handler.mock.calls.length - 1][0].detail;
}

describe('c-ai-proposal-inbox', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('renders a row with old and new values from wire data', async () => {
        const el = await mount([PROPOSAL]);
        const row = el.shadowRoot.querySelector('.proposal-row');
        expect(row).not.toBeNull();
        expect(row.querySelector('.change').textContent).toContain('Prospecting');
        expect(row.querySelector('.change').textContent).toContain('Negotiation');
        expect(row.querySelector('.target-link').getAttribute('href')).toBe('/lightning/r/006000000000001AAA/view');
        expect(el.shadowRoot.querySelector('.empty')).toBeNull();
    });

    it('shows the empty state when there are no proposals', async () => {
        const el = await mount([]);
        expect(el.shadowRoot.querySelector('.empty').textContent).toBe('No AI proposals waiting for you.');
        expect(el.shadowRoot.querySelector('.proposal-row')).toBeNull();
    });

    it('Confirm calls confirm with the proposal id and shows the Applied toast', async () => {
        confirmProposal.mockResolvedValue({ status: 'Applied', message: 'The change was applied.' });
        const el = await mount([PROPOSAL]);
        const handler = jest.fn();
        el.addEventListener(ShowToastEventName, handler);
        el.shadowRoot.querySelector('.confirm-button').click();
        await flush();
        expect(confirmProposal).toHaveBeenCalledWith({ proposalId: PROPOSAL.Id });
        expect(lastToast(handler).variant).toBe('success');
        expect(refreshApex).toHaveBeenCalled();
    });

    it('shows a warning toast for a Stale result', async () => {
        confirmProposal.mockResolvedValue({ status: 'Stale', message: 'The record changed.' });
        const el = await mount([PROPOSAL]);
        const handler = jest.fn();
        el.addEventListener(ShowToastEventName, handler);
        el.shadowRoot.querySelector('.confirm-button').click();
        await flush();
        expect(lastToast(handler).variant).toBe('warning');
    });

    it('shows an error toast when Apex throws', async () => {
        confirmProposal.mockRejectedValue({ body: { message: 'Boom' } });
        const el = await mount([PROPOSAL]);
        const handler = jest.fn();
        el.addEventListener(ShowToastEventName, handler);
        el.shadowRoot.querySelector('.confirm-button').click();
        await flush();
        expect(lastToast(handler).variant).toBe('error');
        expect(lastToast(handler).message).toBe('Boom');
    });

    it('Reject calls reject and shows an info toast', async () => {
        rejectProposal.mockResolvedValue({ status: 'Rejected', message: 'Proposal rejected.' });
        const el = await mount([PROPOSAL]);
        const handler = jest.fn();
        el.addEventListener(ShowToastEventName, handler);
        el.shadowRoot.querySelector('.reject-button').click();
        await flush();
        expect(rejectProposal).toHaveBeenCalledWith({ proposalId: PROPOSAL.Id });
        expect(lastToast(handler).variant).toBe('info');
    });
});
