"""Piles of papers in English to be read all at once: a year of bills, quotes
to compare, and what a person has at home. Every text is made up, by the author
of the rules that read them: `dev` is for tuning, `final` is only reported.

    python3 bench/english/pile.py DIR     makes DIR/dev, DIR/final (PDF and scans) and DIR/<split>.json

British and American papers, one pile of each. The traps are those of real
bills: VAT and sales tax, deposits, a balance brought forward, unit prices, an
account number beside the amount, 03/14/2026 against 14/03/2026.
"""

import importlib.util, json, sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("french_pile", Path(__file__).parent.parent / "french" / "pile.py")
french = importlib.util.module_from_spec(spec)
spec.loader.exec_module(french)
write = french.write

# file, kind, from, date (dd/mm/yyyy), amount, what for, text
DEV = [
    ("bill_01.pdf", "bill", "Brightwell Energy", "14/01/2026", 131.42, "electricity", "Brightwell Energy\nYour electricity bill, 14 January 2026\nMrs Camilla Hartley, 8 Harbour Road, Exeter EX2 4AB\nAccount number 850 4471 220\nPeriod: 10 November 2025 to 9 January 2026\nStanding charge £24.60\nElectricity used 498 kWh at 20.2p: £100.56\nVAT at 5% £6.26\nTotal amount due £131.42\nWe'll take this by Direct Debit on 28 January 2026"),
    ("document(7).pdf", "bill", "Brightwell Energy", "13/03/2026", 142.08, "electricity", "Brightwell Energy\nYour electricity bill, 13 March 2026\nMrs Camilla Hartley, 8 Harbour Road, Exeter EX2 4AB\nAccount number 850 4471 220\nPeriod: 10 January to 9 March 2026\nBalance at your last bill £131.42\nPayment received, thank you -£131.42\nStanding charge £24.60\nElectricity used 552 kWh: £110.71\nVAT at 5% £6.77\nTotal amount due £142.08\nWe'll take this by Direct Debit on 27 March 2026"),
    ("EB2026-0512.pdf", "bill", "Brightwell Energy", "12/05/2026", 96.15, "electricity", "Brightwell Energy\nYour electricity bill, 12 May 2026\nMrs Camilla Hartley, 8 Harbour Road, Exeter EX2 4AB\nAccount number 850 4471 220\nPeriod: 10 March to 9 May 2026\nBalance brought forward £0.00\nStanding charge £24.60\nElectricity used 325 kWh: £66.97\nVAT at 5% £4.58\nTotal amount due £96.15\nWe'll take this by Direct Debit on 28 May 2026"),
    ("download (2).pdf", "bill", "Brightwell Energy", "11/07/2026", 71.30, "electricity", "Brightwell Energy\nYour electricity bill, 11 July 2026\nMrs Camilla Hartley, 8 Harbour Road, Exeter EX2 4AB\nAccount number 850 4471 220\nPeriod: 10 May to 9 July 2026\nStanding charge £24.60\nElectricity used 204 kWh: £43.30\nVAT at 5% £3.40\nTotal amount due £71.30\nWe'll take this by Direct Debit on 28 July 2026"),
    ("scan003.pdf", "bill", "Leaford Plumbing", "03/10/2026", 185.50, "plumbing", "Leaford Plumbing Ltd\n14 Tanner Street, Exeter EX1 2QT\nINVOICE F-2291, 3 October 2026\nTo: Mrs Camilla Hartley\nTracing leak under sink £65.00\nReplacing trap £42.50\nLabour 1.5 hours: £78.00\nTotal £185.50\nPayment due within 30 days."),
    ("IMG_2214.jpg", "bill", "Olive Tree Garden Centre", "12/09/2026", 36.30, "garden", "OLIVE TREE GARDEN CENTRE\nReceipt no. 00871\n12/09/2026 16:42\nCompost 40 L     8.90\nTerracotta pot  12.50\nRose bush       14.90\nTOTAL GBP       36.30\nCARD PAYMENT\nVAT no. 334 2210 87\nThank you for your visit"),
    ("Invoice_8841.pdf", "bill", "Filovia Broadband", "08/02/2026", 32.99, "broadband", "Filovia Broadband\nYour bill, 8 February 2026\nCustomer number 8841 220\nFull Fibre 500 £29.99\nRouter rental £3.00\nSubtotal excluding VAT £27.49\nVAT at 20% £5.50\nTotal to pay £32.99\nDirect Debit on 18 February"),
    ("Invoice_9127.pdf", "bill", "Filovia Broadband", "08/06/2026", 35.98, "broadband", "Filovia Broadband\nYour bill, 8 June 2026\nCustomer number 8841 220\nBalance brought forward from last bill £32.99\nFull Fibre 500 £29.99\nRouter rental £3.00\nCalls outside your plan £2.99\nCharges on this bill including VAT £35.98\nTotal to pay now £68.97\nDirect Debit on 18 June"),
    ("garage.pdf", "bill", "Perrin Motors", "22/04/2026", 412.80, "car", "PERRIN MOTORS\nServicing and MOT, all makes\nInvoice no. 1180\nDate: 22/04/2026\nVehicle: saloon, 52,310 miles\n2 front tyres 178.00\nFitting and balancing 36.00\nOil change and filters 130.00\nNet total 344.00\nVAT 68.80\nTotal payable £412.80"),
    ("boiler_inv.pdf", "bill", "Dunmore Heating & Sons", "05/11/2026", 1249.90, "heating", "Dunmore Heating & Sons\nInvoice 26-311, 5 November 2026\nReplacing circulation pump £890.00\nLabour £151.58\nTotal excluding VAT £1,041.58\nVAT at 20% £208.32\nTotal including VAT £1,249.90\nDeposit paid on 20 October £400.00\nBalance due £849.90"),
    ("dentist receipt.pdf", "bill", "Morley Dental Practice", "17/03/2026", 26.80, "health", "Morley Dental Practice\n3 Market Place, Exeter EX1 1AA\nReceipt, 17 March 2026\nPatient: Camilla Hartley\nBand 1 check-up £26.80\nPaid by card £26.80"),
    ("order-55120.pdf", "bill", "Orvane Home", "30/08/2026", 549.00, "appliances", "Orvane Home\nInvoice for your order 55120\nOrder placed 28 August 2026\nInvoice date 30 August 2026\nOrvane 700 washing machine: £519.00\nDelivery to your floor: £30.00\nOrder total: £549.00\nof which VAT £91.50"),
    ("attachment.pdf", "bill", "Old Harbour Insurance", "02/01/2026", 164.00, "insurance", "Old Harbour Insurance\nRenewal notice, 2 January 2026\nHome insurance, policy 7710-B\nAnnual premium for 2026\nPremium £146.43\nInsurance Premium Tax £17.57\nAmount to pay £164.00 by 31 January 2026"),
    ("water.pdf", "bill", "Exe Valley Water", "19/05/2026", 118.64, "water", "Exe Valley Water\nWater and sewerage bill 2026-77120\nIssued 19 May 2026\nMeter reading: 41 m3\nFresh water £58.30\nSewerage £60.34\nPrevious balance £0.00\nTotal for this bill £118.64\nPrice per litre: £0.0029"),
    ("20260704_scan.jpg", "bill", "The Little Quay", "04/07/2026", 50.70, "restaurant", "THE LITTLE QUAY\nRestaurant\n04/07/2026  Table 12\n2 x Set lunch       37.00\n1 x House wine       9.50\n2 x Coffee           4.20\nTOTAL               50.70\nPaid by card\nSee you again soon"),
    ("HARTLEY_hire.pdf", "bill", "Exeter Tool Hire", "26/06/2026", 74.00, "hire", "Exeter Tool Hire\nHire invoice L-4471\n26 June 2026\nFloor sander, 2 days x £29.50: £59.00\nSanding discs: £15.00\nDeposit returned: £300.00\nTotal inc. VAT: £74.00"),
    ("quote v2.pdf", "quote", "Garner & Sons Decorators", "", 1111.00, "", "Garner & Sons Decorators\nQUOTE no. 512, 6 May 2026, valid for two months\nLiving room and hallway, 46 m2\nPreparing the walls £320\nTwo coats of matt emulsion £791\nTotal including VAT: £1,111\nAccepted by (date and signature)"),
    ("Copy of document.pdf", "other", "", "", 0, "", "ASSURED SHORTHOLD TENANCY AGREEMENT\nHousing Act 1988\nBetween the landlord, Mr Harold Tasker, and the tenant, Mrs Camilla Hartley\nTwo-bedroom flat, second floor, 8 Harbour Road\nTerm: twelve months from 1 February 2026\nRent: £840 per month, payable in advance\nDeposit: £840"),
    ("statement.pdf", "other", "", "", 0, "", "Seaboard Bank\nCurrent account statement no. 11\n1 to 30 November 2026\nBalance brought forward 1,204.18\n03/11 Salary +1,912.00\n05/11 Rent -840.00\n18/11 Supermarket card -74.12\nClosing balance £2,202.06"),
    ("slip.pdf", "other", "", "", 0, "", "PAYSLIP\nMorven Workshops Ltd\nPay period: October 2026\nBasic pay: £2,410.00\nIncome tax: £272.60\nNational Insurance: £109.04\nNet pay: £2,028.36\nHoliday left: 11 days"),
    ("untitled 2.txt", "other", "", "", 0, "", "Pear and almond tart\n\nServes 6\n1 sheet shortcrust pastry\n4 pears\n100g ground almonds\n2 eggs, 80g sugar, 200ml cream"),
]
FINAL = [
    ("a1.pdf", "bill", "Cascadia Gas", "09/02/2026", 208.77, "gas", "Cascadia Gas\nNatural gas statement\nKaren Bennett - 1417 Lake Avenue - Portland, OR 97205\nAccount number: 5590 1177 02\nStatement date: February 9, 2026\nCustomer charge $11.20\nGas used 142 therms $179.77\nTaxes and fees $17.80\nTotal amount due $208.77\nDue date: February 28, 2026"),
    ("a2.pdf", "bill", "Cascadia Gas", "10/04/2026", 154.31, "gas", "Cascadia Gas\nNatural gas statement\nKaren Bennett - 1417 Lake Avenue - Portland, OR 97205\nAccount number: 5590 1177 02\nStatement date: April 10, 2026\nPrevious balance $208.77\nPayment received 02/26/2026 -$208.77\nCurrent charges $154.31\nTotal amount due $154.31\nAutoPay is on: $154.31 will be charged on April 30, 2026"),
    ("a3.pdf", "bill", "Cascadia Gas", "09/12/2025", 188.02, "gas", "Cascadia Gas\nNatural gas statement\nKaren Bennett - 1417 Lake Avenue - Portland, OR 97205\nAccount number: 5590 1177 02\nStatement date: December 9, 2025\nCustomer charge $11.20\nGas used 126 therms $160.48\nTaxes and fees $16.34\nTotal amount due $188.02\nDue date: December 28, 2025"),
    ("b4.pdf", "bill", "Mobilis Wireless", "01/03/2026", 45.00, "phone", "Mobilis Wireless\nYour monthly bill\nMarch 1, 2026\nLine (503) 555-0112\nUnlimited plan $50.00\nAutoPay discount -$5.00\nTotal charged on March 10, 2026 $45.00"),
    ("b5.jpg", "bill", "Kerr Street Bakery", "18/04/2026", 15.55, "groceries", "KERR STREET BAKERY\n04/18/26 08:31 AM\n2 SOURDOUGH       9.00\n1 CINNAMON ROLL   4.25\n1 COFFEE          2.30\nSUBTOTAL         15.55\nTAX               0.00\nTOTAL            15.55\nCASH             20.00\nCHANGE            4.45"),
    ("b6.pdf", "bill", "Lagoff Electric", "27/05/2026", 638.00, "work", "Lagoff Electric LLC\nLicensed electrician, Portland, OR\nInvoice 2026-041\nDate: 05/27/2026\nPanel upgrade\nMaterials $348.00\nLabor $290.00\nTotal $638.00\nPlease make checks payable to Lagoff Electric LLC"),
    ("b7.pdf", "bill", "Trailways Rail", "03/06/2026", 88.00, "train", "Trailways Rail\nPurchase receipt\nPurchased June 3, 2026\nPortland - Seattle, traveling July 11, 2026\n2 passengers\nAdult fare 2 x $44.00\nTotal paid: $88.00\nPaid with card ending 4471"),
    ("c8.pdf", "bill", "Hallmark Veterinary Clinic", "15/09/2026", 96.50, "vet", "Hallmark Veterinary Clinic\nInvoice, September 15, 2026\nPatient: Feather, domestic shorthair\nOffice visit $42.00\nAnnual vaccine $54.50\nTotal $96.50\nPaid today"),
    ("c9.pdf", "bill", "Willamette Hardware", "21/03/2026", 1087.35, "work", "Willamette Hardware\nCUSTOMER INVOICE 330-1187\n03/21/2026\nOak flooring 260 sq ft $958.80\nUnderlayment $74.55\nAdhesive $54.00\nSubtotal $1,087.35\nSales tax 0% $0.00\nTotal $1,087.35\n3 payments of $362.45, first one today"),
    ("d10.pdf", "bill", "Little Elves Daycare", "30/09/2026", 842.16, "childcare", "Little Elves Daycare\nInvoice for September 2026\nIssued September 30, 2026\nChild: Noel Bennett\nFull-time care, 4 weeks $880.16\nAbsence credit -$38.00\nBalance due: $842.16"),
    ("d11.pdf", "bill", "Rose City Lock & Key", "08/08/2026", 145.00, "locksmith", "Rose City Lock & Key\n24-hour emergency service\nService call 08/08/2026\nLockout, front door $120.00\nSaturday surcharge $25.00\nTOTAL: $145.00\nPaid by check"),
    ("d12.pdf", "bill", "Parliament Books", "12/10/2026", 47.80, "books", "Parliament Books\nInvoice no. 7702\nLeeds, 12 October 2026\n3 books £47.80\nVAT 0% £0.00\nTotal £47.80"),
    ("e13.pdf", "bill", "Coyle Chimney Sweeps", "02/10/2026", 72.00, "chimney", "Coyle Chimney Sweeps\nCertificate and invoice\n2 October 2026\nCustomer: Mr Bennett\nSweeping gas flue £60.00\nVAT £12.00\nTotal to pay £72.00\nNext sweep recommended: October 2027"),
    ("e14.pdf", "other", "", "", 0, "", "Azure Health Plan\nExplanation of Benefits - THIS IS NOT A BILL\nOffice visit 09/17/2026: plan paid $109.00\nPharmacy 09/17/2026: plan paid $14.35\nDental care 10/02/2026: plan paid $138.20\nAmount you may owe your provider: $25.00"),
    ("e15.pdf", "quote", "Tanguy Joinery", "", 2310.00, "", "Tanguy Joinery\nEstimate 88, September 4, 2026\nOak front door $1,900.00\nInstallation $410.00\nEstimated total $2,310.00\nEstimate valid for 90 days"),
    ("e16.pdf", "other", "", "", 0, "", "Form 1040 (2025)\nU.S. Individual Income Tax Return\nFiling status: single\nAdjusted gross income: $57,410\nTotal tax: $6,184\nRefund: $412"),
    ("e17.pdf", "other", "", "", 0, "", "The Point Hotel\nBooking confirmation\nArriving November 14, 2026, leaving November 16\nDouble room, garden view, breakfast included\n2 nights: $378\nFree cancellation until November 10"),
    ("e18.pdf", "other", "", "", 0, "", "Limited warranty\nSilvo X2 cordless vacuum\nThis product is covered for two years from the date of purchase, May 9, 2026.\nThe warranty does not cover the battery or wearing parts."),
]
QUOTES = {
    "dev": [
        [("Marchmont Roofing", "£9,100.00", "3 weeks", "10 years", "Marchmont Roofing\nQUOTATION 2026-88, 4 November 2026\nNew roof, 82 m2\nRemoving old tiles £1,450.00\nFitting new tiles £6,133.33\nTotal excluding VAT £7,583.33\nVAT at 20% £1,516.67\nTotal including VAT £9,100.00\nTime on site: 3 weeks\nInsurance-backed guarantee: 10 years\nDeposit with order: 30%"),
         ("Loxley Roofers", "£7,840.00", "12 days", "10 years", "Loxley Roofers\n7 November 2026\nQuote no. 412 for the roof at 8 Harbour Road\nSupplying and fitting tiles £5,733.33\nScaffolding £800.00\nNet £6,533.33\nVAT £1,306.67\nTotal £7,840.00\nWork will take 12 days\nAll work guaranteed for 10 years\n20% deposit"),
         ("The Roof Craftsmen", "£8,420.00", "2 weeks", "", "The Roof Craftsmen\nPrice proposal, 10 November 2026\nTiled roof, 82 m2\nAll works £8,420.00 including VAT\nWe expect the job to take 2 weeks.\nPayment on completion.\nOffer valid until 31 January 2027")],
        [("Moorland Kitchens", "£6,490.00", "6 weeks", "5 years", "Moorland Kitchens\nQuote dated 2 October 2026\nUnits £4,300.00\nWorktop £890.00\nFitting £1,300.00\nTotal including VAT £6,490.00\nLead time: 6 weeks\n5-year guarantee"),
         ("Timber & Co Workshop", "£7,950.00", "10 weeks", "", "Timber & Co Workshop\nQuote 77-B, 9 October 2026\nBespoke oak kitchen\nTotal before VAT £6,625.00\nVAT £1,325.00\nTotal including VAT £7,950.00\nMaking and fitting: 10 weeks\n40% deposit with order")],
    ],
    "final": [
        [("Westside Insulation", "$4,370.00", "4 days", "10 years", "Westside Insulation\nESTIMATE No. D-1093\nPortland, October 12, 2026\nAttic insulation, 1,030 sq ft\nBlown-in insulation $3,120.00\nLabor $1,250.00\nEstimated total $4,370.00\nTime to complete: 4 days\nWarranty: 10 years\n30% deposit on signing"),
         ("Attic & Comfort", "$3,985.00", "1 week", "", "Attic & Comfort\nYour estimate, 10/15/2026\nArea covered 1,030 sq ft\nCellulose $2,900.00\nInstallation $1,085.00\nTotal price $3,985.00\nAllow 1 week for the job\nGood for 60 days"),
         ("Northwest Energy Homes", "$5,210.00", "3 days", "12 years", "Northwest Energy Homes\nProposal 26-557 - October 20, 2026\nWood fiber insulation, 1,030 sq ft\nTotal price, installation included: $5,210.00\nJob completed in 3 days\nMaterials guaranteed 12 years\nNo deposit")],
        [("Leeds Locks", "£1,290.00", "2 weeks", "2 years", "Leeds Locks\nQuote 5521, 3 November 2026\nSecurity door\nDoor £875.00\nFitting £200.00\nTotal excl. VAT £1,075.00\nTotal incl. VAT £1,290.00\nLead time: 2 weeks\nParts guarantee: 2 years"),
         ("Aire Doors", "£1,540.00", "8 days", "5 years", "Aire Doors\nQuotation of 6 November 2026\nSecurity door, fitted the same day\nTotal inc. VAT: £1,540.00\nDelivered within 8 days\n5 year guarantee")],
    ],
}

if __name__ == "__main__":
    out = Path(sys.argv[1])
    for split, papers in (("dev", DEV), ("final", FINAL)):
        (out / split).mkdir(parents=True, exist_ok=True)
        for name, *_, text in papers: write(out / split / name, text)
        for number, group in enumerate(QUOTES[split]):
            folder = out / split / f"devis {number + 1}"
            folder.mkdir(exist_ok=True)
            for index, (*_, text) in enumerate(group): write(folder / f"devis {index + 1}.pdf", text)
        (out / f"{split}.json").write_text(json.dumps({
            "papers": [dict(zip(("file", "kind", "from", "date", "amount", "about"), row[:6])) for row in papers],
            "quotes": [[dict(zip(("from", "amount", "time", "warranty"), row[:4])) for row in group] for group in QUOTES[split]],
        }, ensure_ascii=False, indent=1), encoding="utf-8")
    print("ok", out)
