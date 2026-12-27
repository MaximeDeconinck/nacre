"""Two messy folders in English, as people have them. What is right for each
file is written next to them, not inside. Every text is made up, by the author
of the rules: `a` is for tuning, `b` is only reported.

    python3 bench/english/dossier.py DIR     makes DIR/a (British), DIR/b (American) and DIR/attendu.json
"""

import importlib.util, json, sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("french_dossier", Path(__file__).parent.parent / "french" / "dossier.py")
french = importlib.util.module_from_spec(spec)
spec.loader.exec_module(french)

# name, folder, words of a good name, how to ask for it, text
A = [
    ("scan003.pdf", "Bills", "plumb|leaford|leak", "the plumber's bill", "Leaford Plumbing Ltd\n14 Tanner Street, Exeter EX1 2QT\nINVOICE F-2291, 3 October 2026\nTracing leak under sink £65.00\nReplacing trap £42.50\nLabour 1.5 hours: £78.00\nTotal £185.50\nPayment due within 30 days."),
    ("document(4).pdf", "Bills", "electric|brightwell|energy", "what I paid for the electricity", "Brightwell Energy\nYour electricity bill\nPeriod: 12 August to 11 October 2026\nUsage 412 kWh\nStanding charge £24.60\nCollected by Direct Debit on 28 October: £121.37"),
    ("IMG_2214.jpg", "Bills", "receipt|garden|shopping|purchase", "the receipt from the garden centre", "OLIVE TREE GARDEN CENTRE\nReceipt no. 00871\n12/09/2026 16:42\nCompost 40 L     8.90\nTerracotta pot  12.50\nRose bush       14.90\nTOTAL GBP       36.30\nCARD PAYMENT\nThank you for your visit"),
    ("doc final.docx", "Work", "cv|curriculum|account|resume", "my CV", "Camilla Hartley\nAccounts Assistant\nEmployment history\n2022-2026: Accounts Assistant, Morven Workshops, Exeter\n2019-2022: Bookkeeper, Ferrand & Co\nEducation\nBTEC Business and Accounting, 2019\nSkills: payroll, bank reconciliation, spreadsheets\nLanguages: fluent French"),
    ("untitled 2.txt", "Recipes", "tart|pear|recipe", "the recipe with the pears", "Pear and almond tart\n\nServes 6\n1 sheet shortcrust pastry\n4 pears\n100g ground almonds\n2 eggs, 80g sugar, 200ml cream\n\nHeat the oven to 180C. Roll out the pastry, arrange the pears, pour over the filling. Bake for 35 minutes."),
    ("notes.md", "Recipes", "soup|squash|butternut", "the squash soup", "# Butternut squash soup\n\n- 1 butternut squash\n- 2 potatoes\n- 1 onion\n- 1 litre stock\n\nFry the onion, add the chopped vegetables, cover with stock and simmer for 25 min. Blend with a little cream."),
    ("certificate.pdf", "Health", "vaccin|tetanus|jab", "proof of my jab", "Vale Vaccination Centre\nCertificate of vaccination\nI, Dr Ines Caron, certify that I gave the diphtheria, tetanus and polio booster on 4 March 2026.\nNext booster recommended: 2036.\nBatch: K22817"),
    ("20260917_1.pdf", "Health", "prescription|medic|amoxi", "the doctor's prescription", "Dr Paul Rivers, General Practitioner\n17 September 2026\nPRESCRIPTION\nAmoxicillin 500mg: one capsule three times a day for 6 days\nParacetamol 500mg for pain or fever, no more than 8 a day\nSaline nasal spray"),
    ("IMG_2230.jpg", "Health", "blood|test|lab|result", "my blood test results", "MARKET STREET LABORATORY\nTest results, 22/09/2026\nFasting blood sample\nGlucose        5.1 mmol/L\nCholesterol    4.8 mmol/L\nFerritin       64 ug/L\nYour doctor will explain these results"),
    ("download.pdf", "Bank and tax", "tax", "my tax calculation", "HM Revenue & Customs\nTax calculation for 2025-26\nIncome from employment: £27,410\nPersonal allowance: £12,570\nIncome Tax due: £2,968\nTax already deducted under PAYE: £2,968\nYou do not need to pay anything."),
    ("statement.pdf", "Bank and tax", "statement|account|bank", "November's bank statement", "Seaboard Bank\nCurrent account statement no. 11\n1 to 30 November 2026\nBalance brought forward 1,204.18\n03/11 Salary +1,912.00\n05/11 Rent -840.00\n18/11 Supermarket card -74.12\nClosing balance £2,202.06"),
    ("Copy of document.pdf", "Contracts and insurance", "tenancy|lease|rent|flat|agreement", "my tenancy agreement", "ASSURED SHORTHOLD TENANCY AGREEMENT\nHousing Act 1988\nBetween the landlord, Mr Harold Tasker, and the tenant, Mrs Camilla Hartley\nTwo-bedroom flat, second floor, 8 Harbour Road\nTerm: twelve months from 1 February 2026\nRent: £840 per month, payable in advance\nDeposit: £840"),
    ("AF_88213.pdf", "Contracts and insurance", "insurance|car|motor", "the car insurance", "Three Rivers Mutual\nMotor insurance policy no. 88213\nInsured vehicle: saloon, first registered in 2019\nCover: third party, fire and theft, windscreen\nExcess: £250\nBreakdown cover from home\nRenews every year on 1 March"),
    ("booking.pdf", "Travel", "train|ticket|bristol", "my train tickets", "Your e-ticket\nExeter St Davids to Bristol Temple Meads\nSaturday 14 November 2026, departs 09:12, arrives 10:18\nCoach G, seat 43, window\nBooking reference: QXTB7L\nPlease show this ticket on board."),
    ("confirmation.pdf", "Travel", "hotel|booking|reserv|stay|room", "the hotel booking", "The Point Hotel\nBooking confirmation\nArriving 14 November 2026, leaving 16 November\nDouble room with garden view, breakfast included\n2 nights: £178\nFree cancellation until 10 November"),
    ("chapter.docx", "School and studies", "revolution|history|lesson", "the lesson on the Industrial Revolution", "History, Year 9\nChapter 5: the Industrial Revolution\nI. Before the factories\nIn 1750 most people in Britain worked on the land. By 1850 half of them lived in towns.\nTo learn for the test: the dates, what a mill town was."),
    ("export.csv", "Bank and tax", "budget|spend|expense|account", "my budget for the month", "Category;Planned;Spent\nRent;840;840\nGroceries;320;298\nTransport;75;82\nGoing out;90;61\nSavings;150;150"),
    ("washer.pdf", "Manuals and warranties", "wash|manual|guide", "the washing machine manual", "Orvane 700 washing machine\nUser manual\n1. Before first use, remove the transport bolts.\n2. Choosing a programme: cotton, synthetics, wool, quick 30 min.\nCleaning the filter: every three months.\nError codes: E2 water supply closed."),
    ("IMG_0031.jpg", "Photos", "owl|bird", "the photo of the owl", "Animals/Owl.heic"),
    ("IMG_0032.jpg", "Photos", "zebra|animal", "the photo of the zebra", "Animals/Zebra.heic"),
    ("Screenshot 2026-11-02 at 10.14.22.png", "Screenshots", "", "", "Settings\nGeneral\nSoftware Update\nYour Mac is up to date"),
    ("letter.docx", "Work", "cover|application|letter", "my cover letter", "Application for the post of Accounts Assistant\n\nDear Sir or Madam,\nI was very interested to read your advertisement. After seven years in practice and then in industry, I would like to join a smaller team.\nI would be glad to tell you more at an interview.\nYours faithfully,\nCamilla Hartley"),
    ("slip.pdf", "Work", "pay|salary|wage", "my October payslip", "PAYSLIP\nMorven Workshops Ltd\nPay period: October 2026\nBasic pay: £2,410.00\nIncome tax: £272.60\nNational Insurance: £109.04\nNet pay: £2,028.36\nHoliday left: 11 days"),
    ("hoover.pdf", "Manuals and warranties", "guarantee|warranty|vacuum|silvo", "the guarantee for the vacuum cleaner", "Guarantee certificate\nSilvo X2 cordless vacuum cleaner\nThis product is guaranteed for two years from the date of purchase, 9 May 2026.\nThe guarantee does not cover the battery or wearing parts.\nCustomer service: keep this certificate."),
]
B = [
    ("attachment.pdf", "Bills", "internet|fiber|broadband|filovia|phone", "the internet bill", "Filovia Internet\nYour bill for November 2026\nFiber 500 plan: $59.99\nModem rental: $10.00\nTaxes and fees: $4.12\nTotal due: $74.11\nAutoPay on December 8"),
    ("quote v2.pdf", "Bills", "quote|estimate|paint|garner", "the estimate for the painting", "Garner & Sons Painting\nESTIMATE no. 512, good for 60 days\nLiving room and hallway, 495 sq ft\nPrepping the walls $420\nTwo coats of matte paint $890\nEstimated total: $1,310\nAccepted by (signature and date)"),
    ("IMG_3001.jpg", "Bills", "restaurant|check|meal|receipt|quay|dinner|lunch", "the check from the restaurant", "THE LITTLE QUAY\nRestaurant\nTable 12   2 guests\n2 x Lunch special    37.00\n1 x House wine        9.50\n2 x Coffee            4.20\nSUBTOTAL             50.70\nTIP                  10.00\nTOTAL                60.70\nThank you, come again"),
    ("text.rtf", "Recipes", "bread|sourdough", "how to make the bread", "Sourdough bread\n4 cups bread flour\n1 1/3 cups water\n1/2 cup active starter\n2 tsp salt\nKnead, let it rise for 4 hours, shape, then a night in the fridge. Bake in a Dutch oven for 45 minutes at 465F."),
    ("untitled.txt", "Recipes", "pancake|batter|recipe", "grandma's pancakes", "grandma's pancakes\n2 cups flour\n3 eggs\n2 cups milk\n4 tbsp melted butter\npinch of salt\nlet it sit for an hour before cooking"),
    ("rpt.pdf", "Health", "x-?ray|knee|imaging|report", "the knee X-ray report", "St. Rock Imaging\nRadiology report: right knee X-ray\nIndication: pain after a fall\nFindings: no fracture seen. Joint space preserved.\nImpression: normal exam of the bone."),
    ("glasses.pdf", "Health", "glasses|eye|vision|lens|optom|optic", "my prescription for glasses", "Dr. Helen Moreau, OD\nEyeglass prescription\nRight eye: -1.75\nLeft eye: -2.25 (-0.50 x 90)\nDistance vision. Expires in two years.\nApril 6, 2026"),
    ("scan0012.pdf", "Health", "benefit|insur|health|claim|azure", "what my health plan paid", "Azure Health Plan\nExplanation of Benefits - THIS IS NOT A BILL\nOffice visit 09/17/2026: plan paid $109.00\nPharmacy 09/17/2026: plan paid $14.35\nDental care 10/02/2026: plan paid $138.20\nAmount you may owe your provider: $25.00"),
    ("pt.pdf", "Bank and tax", "property|tax", "the property tax", "Franklin County Treasurer\n2026 Real Estate Property Tax\nParcel 010-221940, 814 Maple Street\nAssessed value: $184,200\nAmount due by October 15: $2,934.00\nPay online, by mail or in person"),
    ("savings.pdf", "Bank and tax", "saving|interest|1099", "the interest on my savings", "Estuary Credit Union\nSavings account: annual summary\nBalance on December 31, 2025: $5,320.00\nInterest earned: $192.40\nCurrent rate: 3.7% APY"),
    ("contract def.pdf", "Contracts and insurance", "renter|insurance|home|policy", "my renter's insurance", "Old Harbor Insurance\nRenters policy 7710-B\nTwo-bedroom apartment, primary residence\nCoverage: water damage, fire, theft, personal liability\nAnnual premium: $164\nDeductible: $500"),
    ("terms.pdf", "Contracts and insurance", "gym|membership|contract|tempo|fitness", "my gym membership", "Tempo Fitness\nGym membership agreement\nThe member agrees to a twelve-month term starting October 1, 2026.\nDues: $27 per month\nCancellation: one month's notice in writing."),
    ("boarding.pdf", "Travel", "flight|boarding|lisbon|plane", "the boarding pass", "Boarding pass\nBoston - Lisbon\nFlight LZ 418, April 3, 2026\nBoarding 6:25 PM, gate B12\nSeat 21F\nOne carry-on bag included"),
    ("program.docx", "Travel", "lisbon|itinerary|trip|plan", "the plan for Lisbon", "Lisbon, five days\nDay 1: arrive, walk around Alfama, dinner near the lookout\nDay 2: Belem, the monastery, then the tower\nDay 3: train to Sintra\nDay 4: beach at Cascais\nRemember to book the elevator and the castle tickets"),
    ("hw.pdf", "School and studies", "math|fraction|worksheet|homework", "the math homework", "Math, Grade 5\nWorksheet: fractions\nProblem 1. Work out 3/4 + 5/8.\nProblem 2. Simplify 42/56.\nProblem 3. A cyclist rides 2/5 of a 60-mile route. How far is left?\nDue Thursday"),
    ("report.pdf", "School and studies", "report|grade|semester|school", "the report card", "Four Winds Middle School\nReport card, first semester\nGrade 7\nEnglish B+, Math B-, French A, Science A-\nGeneral comment: a solid semester, please take part more in class."),
    ("oven.pdf", "Manuals and warranties", "oven|manual|guide", "the oven manual", "Brasello wall oven\nUser manual\nSetting the clock: press M for three seconds.\nModes: convection, broil, bake.\nSelf-cleaning: take out the racks, lasts 2 hours.\nDo not open the door during the cycle."),
    ("assembly.pdf", "Manuals and warranties", "shel|bookcase|assembly", "how to put the shelf together", "Lindal bookcase\nAssembly instructions\nIn the box: 4 posts, 5 shelves, 20 A screws, 8 B brackets\nStep 1: attach the posts with the A screws.\nStep 2: put in the shelves.\nAnchor the bookcase to the wall with the brackets."),
    ("meeting.txt", "Work", "meeting|team|notes|minutes", "the notes from the team meeting", "Team meeting, November 9\nPresent: Salma, Ian, Camilla\n- Month-end close moved up to the 28th\n- Ian trains the new hire on payroll\n- Next client check-in on the 16th at 2 PM\nTo do for Monday: overdue accounts list"),
    ("scan0044.pdf", "Work", "employment|offer|contract|job|agreement", "my employment contract", "EMPLOYMENT AGREEMENT\nBetween Morven Workshops Inc. and Camilla Hartley\nPosition: Accounting Assistant, full-time\nStart date: September 6, 2022\nProbation period: 90 days\nAnnual salary: $41,600.00\nHours: 40 per week"),
    ("DSC_100.jpg", "Photos", "parrot|macaw|bird", "the photo of the parrot", "Animals/Parrot.heic"),
    ("DSC_101.jpg", "Photos", "penguin|bird", "the photo of the penguin", "Animals/Penguin.heic"),
    ("DSC_102.jpg", "Photos", "sunflower|flower", "the photo of the sunflower", "Flowers/Sunflower.heic"),
    ("Screen Shot 2026-12-01 at 6.40.07 PM.png", "Screenshots", "", "", "Music\nListen Now\nPlaylists\nRecently Added"),
]

if __name__ == "__main__":
    out = Path(sys.argv[1]).resolve()
    for split, files in (("a", A), ("b", B)):
        french.make(out / split, files)
    truth = {split: [{"name": n, "folder": f, "words": w, "ask": q} for n, f, w, q, _ in files] for split, files in (("a", A), ("b", B))}
    (out / "attendu.json").write_text(json.dumps(truth, ensure_ascii=False, indent=1), encoding="utf-8")
    print(out)
