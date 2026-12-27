"""A pile of papers to be read all at once: a year of bills, four quotes for the
same job, and papers that are not bills. Every text is made up.

    python3 pile.py DIR     makes DIR/final (PDFs and pictures) and DIR/final.json

One person, Nora Whitfield, lived in Leeds until June 2026 and in Columbus, Ohio,
from July: British bills first, American ones after. For each paper: what it is,
who it is from, its date and its amount, tax included. `kind` and the dates of
the truth keep the French conventions (facture, devis, autre; day/month/year),
even when the paper itself writes the month first. The traps are those of real
bills: before tax, tax, deposits, a balance brought forward (always settled),
account numbers, prices of one unit.
"""

import json, subprocess, sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

# file, kind, from, date, amount, what for (electricity, internet…), text
DEV = []
FINAL = [
    # Leeds, January to June 2026.
    ("a1.pdf", "facture", "Thornfield Energy", "12/01/2026", 135.61, "electricity", "Thornfield Energy\nYour electricity bill\nMs Nora Whitfield, 5 Quarry Rise, Leeds LS6 3HT\nAccount number: 8500 4417 2296\nBill date: 12 January 2026\nBalance brought forward £98.40\nPayment received 2 January, thank you -£98.40\nStanding charge £28.21\nElectricity used, 412 kWh at 24.50p £100.94\nVAT at 5% £6.46\nTotal to pay £135.61\nWe will take this by direct debit on 26 January 2026"),
    ("a2.pdf", "facture", "Thornfield Energy", "14/04/2026", 105.96, "electricity", "Thornfield Energy\nYour electricity bill\nMs Nora Whitfield, 5 Quarry Rise, Leeds LS6 3HT\nAccount number: 8500 4417 2296\nBill date: 14 April 2026\nBalance brought forward £135.61\nPayment received 26 January, thank you -£135.61\nStanding charge £27.90\nElectricity used, 298 kWh at 24.50p £73.01\nVAT at 5% £5.05\nTotal to pay £105.96\nWe will take this by direct debit on 28 April 2026"),
    ("document(3).pdf", "facture", "Thornfield Energy", "30/06/2026", 73.17, "electricity", "Thornfield Energy\nYour final electricity bill\nMs Nora Whitfield, 5 Quarry Rise, Leeds LS6 3HT\nAccount number: 8500 4417 2296\nBill date: 30 June 2026\nBalance brought forward £105.96\nPayment received 28 April, thank you -£105.96\nStanding charge £23.87\nElectricity used, 187 kWh at 24.50p £45.82\nVAT at 5% £3.48\nTotal to pay £73.17\nYour account is now closed"),
    ("IMG_4410.jpg", "facture", "Hollin Bank Garden Centre", "18/04/2026", 33.73, "garden", "HOLLIN BANK GARDEN CENTRE\nReceipt no. 20418\n18/04/2026 11:26\n2 COMPOST 50L @ 6.99    13.98\n1 TROWEL                 8.50\n3 LAVENDER @ 3.75       11.25\nTOTAL GBP               33.73\nCASH                    40.00\nCHANGE                   6.27"),
    ("inv2231.pdf", "facture", "Dobson & Daughter Plumbing", "03/03/2026", 192.00, "plumbing", "Dobson & Daughter Plumbing\nInvoice 2231\nDate: 3 March 2026\nFor: Ms N. Whitfield, 5 Quarry Rise, Leeds\nNew kitchen tap £64.00\nLabour, 2 hours at £48.00 £96.00\nTotal before VAT £160.00\nVAT at 20% £32.00\nTotal £192.00\nDeposit paid on 24 February £50.00\nBalance to pay £142.00\nPlease pay within 14 days"),
    ("letter march.pdf", "facture", "Northbeck City Council", "09/03/2026", 1782.00, "council tax", "Northbeck City Council\nCouncil tax bill 2026/27\nDate of issue: 9 March 2026\nMs N. Whitfield, 5 Quarry Rise, Leeds LS6 3HT\nAccount reference: 3001 7714\nProperty band: C\nTotal for the year £1,782.00\nHow to pay: 10 monthly instalments of £178.20\nFirst instalment due on 1 April 2026"),
    ("RB-90177.pdf", "facture", "Ripple Broadband", "05/05/2026", 38.00, "internet", "Ripple Broadband\nInvoice RB-90177\nInvoice date: 5 May 2026\nCustomer number: 1184 202\nFibre 150 £29.17\nRouter rental £2.50\nTotal excluding VAT £31.67\nVAT at 20% £6.33\nAmount due £38.00\nDirect debit on 19 May 2026"),
    ("scan_0092.jpg", "facture", "Beckside Veterinary Centre", "22/05/2026", 110.00, "vet", "BECKSIDE VETERINARY CENTRE\nInvoice 7705        22 May 2026\nPatient: Marmalade, cat\nConsultation            44.00\nBooster vaccination     52.50\nWorming tablets 2x6.75  13.50\nTotal including VAT   £110.00\nPaid by card, thank you"),
    # Columbus, July to December 2026: the month comes first in the dates.
    ("statement.pdf", "facture", "Tri-County Electric Co-op", "11/08/2026", 111.32, "electricity", "Tri-County Electric Co-op\nMonthly statement\nNora Whitfield, 1846 Sycamore Street, Columbus, OH 43206\nAccount number: 55-204-8817\nStatement date: 08/11/2026\nPrevious balance $41.12\nPayment received, thank you -$41.12\nCustomer charge $14.00\nEnergy, 734 kWh at $0.1240 $91.02\nTaxes $6.30\nTotal amount due $111.32\nDue by 09/01/2026"),
    ("statement (1).pdf", "facture", "Tri-County Electric Co-op", "09/10/2026", 82.14, "electricity", "Tri-County Electric Co-op\nMonthly statement\nNora Whitfield, 1846 Sycamore Street, Columbus, OH 43206\nAccount number: 55-204-8817\nStatement date: 10/09/2026\nPrevious balance $96.75\nPayment received, thank you -$96.75\nCustomer charge $14.00\nEnergy, 512 kWh at $0.1240 $63.49\nTaxes $4.65\nTotal amount due $82.14\nDue by 11/01/2026"),
    ("IMG_4688.jpg", "facture", "Miller's Corner Market", "18/07/2026", 25.31, "groceries", "MILLER'S CORNER MARKET\n07/18/2026   5:42 PM\nMILK 1 GAL               3.89\nEGGS                     4.29\nPEACHES 2.4 LB @ 1.99    4.78\nCOFFEE                  11.49\nSUBTOTAL                24.45\nTAX                      0.86\nTOTAL                   25.31\nDEBIT CARD              25.31"),
    ("10482.pdf", "facture", "Lenny's Auto Care", "23/09/2026", 503.03, "car", "Lenny's Auto Care\nInvoice #10482\nDate: 09/23/2026\nCustomer: Nora Whitfield\nMileage: 48,210\nFront brake pads $118.00\n2 rotors at $64.50 $129.00\nLabor, 2.5 hours at $95.00 $237.50\nSubtotal $484.50\nSales tax on parts $18.53\nTotal $503.03"),
    ("download.pdf", "facture", "Maple Row Dental", "02/10/2026", 249.00, "dentist", "Maple Row Dental\nReceipt for Nora Whitfield\nOctober 2, 2026\nExam and cleaning $185.00\n2 X-rays at $32.00 $64.00\nTotal $249.00\nPaid in full by card $249.00\nNext visit: April 2027"),
    ("order66120.pdf", "facture", "Harlan & Pike Home", "29/07/2026", 1116.93, "furniture", "Harlan & Pike Home\nInvoice for order 66120\nInvoice date: 07/29/2026\nOak table $640.00\n4 chairs at $85.00 each $340.00\nDelivery $59.00\nSubtotal $1,039.00\nSales tax $77.93\nOrder total $1,116.93\nDeposit charged on 07/25/2026 $300.00\nBalance charged on delivery $816.93"),
    ("untitled.pdf", "facture", "Plainview Wireless", "03/11/2026", 67.46, "phone", "Plainview Wireless\nYour bill\nBill date: Nov 3, 2026\nAccount: 440-118-2093\n2 lines at $35.00 each $70.00\nAutopay discount -$10.00\nTaxes and fees $7.46\nTotal due $67.46\nAutopay will run on Nov 18, 2026"),
    # Four quotes for the same fence.
    ("q1.pdf", "devis", "Straightline Fencing", "", 5826.50, "", "Straightline Fencing\nESTIMATE 2071\nOctober 6, 2026\nFor Nora Whitfield, 1846 Sycamore Street\nCedar fence, 120 feet long, 6 feet high\nMaterials $3,420.00\nLabor $2,150.00\nSales tax $256.50\nTotal $5,826.50\nThe work takes 4 days\nWarranty: 5 years\n30% deposit to book"),
    ("q2.pdf", "devis", "Post & Rail Brothers", "", 5400.00, "", "Post & Rail Brothers\nQuote for Nora Whitfield, 10/08/2026\n120 feet of cedar fence at $41.00 per foot $4,920.00\nTaking down the old fence $480.00\nTotal, tax included $5,400.00\nAbout 1 week on site\nWarranty: 2 years\nHalf up front, half when done"),
    ("photo quote.jpg", "devis", "Greenline Yard & Fence", "", 4962.50, "", "GREENLINE YARD & FENCE\nProposal, 10/13/2026\nFor: Nora Whitfield\nCedar fence, 120 ft, 6 ft high\nPrice before tax     $4,700.00\nSales tax              $262.50\nTOTAL                $4,962.50\nTime on site: 8 days\nNo deposit needed"),
    ("q4.pdf", "devis", "Hearth & Hedge Builders", "", 6310.00, "", "Hearth & Hedge Builders\nQuotation no. 318\nOctober 16, 2026\nCedar fence, 120 feet, stained on both sides\nAll work and materials, tax included: $6,310.00\n6 working days\nGuaranteed for 10 years\nDeposit: $900.00"),
    # Not bills: they are to stay out of the table.
    ("may.pdf", "autre", "", "", 0, "", "PAYSLIP\nHawksworth Primary School\nEmployee: Nora Whitfield\nMonth: May 2026\nGross pay £2,284.00\nIncome tax £247.20\nNational Insurance £98.90\nNet pay £1,937.90"),
    ("signed.pdf", "autre", "", "", 0, "", "RESIDENTIAL LEASE\nLandlord: Vernon Tate\nTenant: Nora Whitfield\nHome: 1846 Sycamore Street, Columbus, OH 43206\nTerm: 12 months from July 1, 2026\nMonthly rent: $1,275.00, due on the 1st\nSecurity deposit: $1,275.00\nNotice to leave: 60 days, in writing\nPets: one cat is allowed"),
    ("oct.pdf", "autre", "", "", 0, "", "First Prairie Credit Union\nChecking account statement\nOctober 1 to October 31, 2026\nBeginning balance $2,310.44\n10/01 Rent -$1,275.00\n10/15 Payroll +$2,046.18\n10/21 Grocery store -$88.31\nEnding balance $2,993.31"),
    ("IMG_4702.jpg", "autre", "", "", 0, "", "WARRANTY CARD\nTilly stand mixer, model TM-40\nSerial number: 90233817\nCovered for 3 years from the date\nof purchase, August 15, 2026.\nThe bowl and the whisk are not covered."),
    ("eticket.pdf", "autre", "", "", 0, "", "Skylark Airways\nE-ticket, booking code H7QK2M\nPassenger: Nora Whitfield\nManchester to Columbus, Sunday 28 June 2026\nDeparts 10:35, terminal 2\nSeat 31C\nOne cabin bag and one 23 kg suitcase"),
]
# The same four quotes: who, total, how long, how it is guaranteed.
QUOTES = {"dev": [], "final": [[
    ("Straightline Fencing", "$5,826.50", "4 days", "5 years"),
    ("Post & Rail Brothers", "$5,400.00", "1 week", "2 years"),
    ("Greenline Yard & Fence", "$4,962.50", "8 days", ""),
    ("Hearth & Hedge Builders", "$6,310.00", "6 days", "10 years"),
]]}


def scan(path, text, wide=1000):
    lines, font = text.split("\n"), ImageFont.truetype("/System/Library/Fonts/Supplemental/Courier New Bold.ttf", 30)
    page = Image.new("RGB", (wide, 140 + 48 * len(lines)), (246, 244, 238))
    pen = ImageDraw.Draw(page)
    for index, line in enumerate(lines): pen.text((90, 70 + 48 * index), line, font=font, fill=(42, 40, 44))
    page.rotate(0.8, expand=True, fillcolor=(205, 200, 192)).save(path, quality=82)


def pdf(path, text):
    source = path.with_suffix(".tmp.txt")
    source.write_text(text, encoding="utf-8")
    out = subprocess.run(["cupsfilter", "-i", "text/plain", "-m", "application/pdf", source], capture_output=True)
    source.unlink()
    if not out.stdout.startswith(b"%PDF"): sys.exit(f"cupsfilter made no PDF for {path.name}")
    path.write_bytes(out.stdout)


def write(path, text):
    if path.suffix == ".jpg": scan(path, text)
    elif path.suffix == ".txt": path.write_text(text, encoding="utf-8")
    else: pdf(path, text)


if __name__ == "__main__":
    out = Path(sys.argv[1])
    for split, papers in (("dev", DEV), ("final", FINAL)):
        if not papers: continue
        (out / split).mkdir(parents=True, exist_ok=True)
        for name, *_, text in papers: write(out / split / name, text)
        (out / f"{split}.json").write_text(json.dumps({
            "papers": [dict(zip(("file", "kind", "from", "date", "amount", "about"), row[:6])) for row in papers],
            "quotes": [[dict(zip(("from", "amount", "time", "warranty"), row)) for row in group] for group in QUOTES[split]],
        }, ensure_ascii=False, indent=1), encoding="utf-8")
    print("ok", out)
