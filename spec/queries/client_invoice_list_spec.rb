require "rails_helper"

# The invoice tabs in SQL: the same split as ClientInvoice#balance makes in Ruby, counts over the whole list, and paging.
RSpec.describe "Client invoice list", type: :request do
  let(:company) { create(:company) }

  before do
    within_tenant(company) do
      google = create(:client, name: "Google")
      meta = create(:client, name: "Meta")
      make = lambda do |name, client: google, status: "issued", total: 100, paid: nil, **attrs|
        open = status.in?(%w[draft todo])
        invoice = ClientInvoice.create!({ client:, status:, total:, number: (name unless open), bill_to_name: name,
                                          issued_on: (Date.new(2026, 10, 1) unless open) }.merge(attrs))
        invoice.payments.create!(paid_on: Date.new(2026, 10, 5), amount: paid, method: "PayNow") if paid
        invoice
      end
      credit = lambda do |invoice, total, status: "issued", applied: 0|
        make.("CN-#{invoice.number}", kind: "credit_note", invoice:, status:, total:, credit_applied: applied)
      end
      make.("DRAFT", status: "draft")
      make.("TODO", status: "todo")
      make.("OPEN")
      make.("PART", paid: 40)
      make.("PAID", paid: 100)
      credit.(make.("CREDITED", paid: 40), 60)
      credit.(make.("APPLIED"), 100, applied: 30) # only 70 still counts against it
      credit.(make.("VOIDCN"), 100, status: "void")
      make.("VOID", status: "void")
      make.("META", client: meta)
      make.("CN-DRAFT", kind: "credit_note", status: "draft")
    end
    sign_in_as(create(:user, company:, permissions: %w[finance]))
  end

  def numbers(**params)
    get api_v1_finance_invoices_path, params: params
    expect(response).to have_http_status(:ok), json.inspect
    json[:data].pluck(:bill_to_name)
  end

  it "splits the tabs as the balance does and counts every tab" do
    unpaid = numbers(tab: "unpaid")
    expect(unpaid).to contain_exactly("OPEN", "PART", "APPLIED", "VOIDCN", "META")
    paid = numbers(tab: "paid")
    expect(paid).to contain_exactly("PAID", "CREDITED")
    expect(json[:meta]).to include(tab: "paid", count: 2, counts: { drafts: 2, in_log: 1, unpaid: 5, paid: 2, void: 1, credit_notes: 4 })
    expect(numbers).to contain_exactly("DRAFT", "CN-DRAFT")
    expect(numbers(tab: "in_log")).to eq([ "TODO" ])
    expect(numbers(tab: "void")).to eq([ "VOID" ])

    within_tenant(company) do
      issued = ClientInvoice.invoice.issued.includes(:payments, :credit_notes).to_a
      expect(unpaid).to match_array(issued.select { it.balance > 0 }.map(&:bill_to_name))
      expect(paid).to match_array(issued.select { it.balance <= 0 }.map(&:bill_to_name))
    end
  end

  it "counts under the client and search, and pages" do
    expect(numbers(tab: "unpaid", q: "meta")).to eq([ "META" ])
    expect(json[:meta][:counts]).to include(unpaid: 1, paid: 0, drafts: 0)
    expect(numbers(tab: "unpaid", limit: 2, page: 3).size).to eq(1)
    expect(json[:meta]).to include(page: 3, limit: 2, count: 5, pages: 3)
    expect(numbers(tab: "nonsense").size).to eq(2)
    expect(json[:meta][:tab]).to eq("drafts")
  end
end
