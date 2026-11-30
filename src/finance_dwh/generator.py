"""Synthetic finance source data generator.

Simulates the monthly extracts of a mid-size Hungarian company's ERP system
(local currency HUF, customers and vendors in HUF and EUR) and writes them as
Parquet files, partitioned by month:

    data/source/
        master/chart_of_accounts.parquet
        master/customers.parquet
        master/vendors.parquet
        master/budget.parquet
        cost_centers/snapshot=YYYY-MM/cost_centers.parquet      monthly snapshots (SCD2 input)
        gl_journal_lines/year=YYYY/month=MM/part.parquet
        ar_invoices/year=YYYY/month=MM/part.parquet
        ar_receipts/year=YYYY/month=MM/part.parquet
        ap_invoices/year=YYYY/month=MM/part.parquet
        ap_payments/year=YYYY/month=MM/part.parquet
        dq_manifest.json                                         injected data quality issues

Deliberate data quality issues are injected so the warehouse has something to
detect: unbalanced journals, unknown and closed cost centers, postings into a
closed period, duplicate vendor invoices and receipts without an invoice.
"""

from __future__ import annotations

import json
import random
from dataclasses import dataclass, field
from datetime import date, datetime, timedelta
from decimal import Decimal
from pathlib import Path

import pyarrow as pa
import pyarrow.parquet as pq
from faker import Faker

MONEY = pa.decimal128(19, 2)
VAT_RATE = Decimal("0.27")
CLOSE_DAY = 5  # a month is closed on the 5th day of the next month

# --------------------------------------------------------------------------- #
# Master data
# --------------------------------------------------------------------------- #

# (code, name, account_type, parent_code) - 3 levels: class -> group -> account
CHART_OF_ACCOUNTS = [
    ("1", "Non-current assets", "Asset", None),
    ("11", "Property, plant and equipment", "Asset", "1"),
    ("1130", "Equipment", "Asset", "11"),
    ("1190", "Accumulated depreciation", "Asset", "11"),
    ("2", "Inventories", "Asset", None),
    ("21", "Goods", "Asset", "2"),
    ("2110", "Goods for resale", "Asset", "21"),
    ("3", "Receivables and cash", "Asset", None),
    ("31", "Trade receivables", "Asset", "3"),
    ("3110", "Trade receivables - customers", "Asset", "31"),
    ("38", "Cash and bank", "Asset", "3"),
    ("3841", "Bank account HUF", "Asset", "38"),
    ("4", "Equity and liabilities", "Liability", None),
    ("41", "Equity", "Equity", "4"),
    ("4110", "Share capital", "Equity", "41"),
    ("45", "Trade payables", "Liability", "4"),
    ("4540", "Trade payables - vendors", "Liability", "45"),
    ("46", "Tax liabilities", "Liability", "4"),
    ("4660", "Input VAT", "Asset", "46"),
    ("4670", "Output VAT", "Liability", "46"),
    ("47", "Payroll liabilities", "Liability", "4"),
    ("4710", "Net wages payable", "Liability", "47"),
    ("5", "Operating expenses", "Expense", None),
    ("51", "Materials", "Expense", "5"),
    ("5110", "Materials and supplies", "Expense", "51"),
    ("52", "Services", "Expense", "5"),
    ("5210", "Rent", "Expense", "52"),
    ("5220", "Utilities", "Expense", "52"),
    ("5230", "IT services", "Expense", "52"),
    ("5240", "Marketing", "Expense", "52"),
    ("5250", "Travel", "Expense", "52"),
    ("5290", "Other services", "Expense", "52"),
    ("54", "Personnel costs", "Expense", "5"),
    ("5410", "Salaries", "Expense", "54"),
    ("56", "Social contributions", "Expense", "5"),
    ("5610", "Employer social contributions", "Expense", "56"),
    ("57", "Depreciation", "Expense", "5"),
    ("5710", "Depreciation expense", "Expense", "57"),
    ("8", "Cost of sales", "Expense", None),
    ("81", "Cost of goods sold", "Expense", "8"),
    ("8140", "Cost of goods sold", "Expense", "81"),
    ("9", "Revenue", "Revenue", None),
    ("91", "Sales revenue", "Revenue", "9"),
    ("9110", "Domestic sales", "Revenue", "91"),
    ("9120", "Export sales", "Revenue", "91"),
]

# (code, name, department, headcount, closed_after_month_index or None)
COST_CENTERS = [
    ("CC100", "Finance", "Back office", 6, None),
    ("CC200", "Sales", "Commercial", 12, None),
    ("CC300", "Operations", "Operations", 18, None),
    ("CC400", "IT", "Back office", 7, None),
    ("CC500", "HR", "Back office", 3, None),
    ("CC600", "Marketing", "Commercial", 5, None),
    ("CC650", "Events", "Commercial", 2, 14),  # closed after the 15th month
]

# vendor expense accounts and their weights
AP_ACCOUNTS = [
    ("2110", 40),
    ("5110", 15),
    ("5210", 6),
    ("5220", 8),
    ("5230", 10),
    ("5240", 9),
    ("5250", 6),
    ("5290", 6),
]

MONTHLY_GROSS_SALARY = Decimal("950000")
SOCIAL_CONTRIBUTION_RATE = Decimal("0.13")
NET_WAGE_RATE = Decimal("0.665")


def money(value: float | Decimal) -> Decimal:
    return Decimal(str(value)).quantize(Decimal("0.01"))


def month_start(year: int, month: int) -> date:
    return date(year, month, 1)


def add_months(d: date, months: int) -> date:
    m = d.month - 1 + months
    return date(d.year + m // 12, m % 12 + 1, 1)


def month_end(d: date) -> date:
    return add_months(d, 1) - timedelta(days=1)


# --------------------------------------------------------------------------- #
# Generator
# --------------------------------------------------------------------------- #


@dataclass
class FinanceDataGenerator:
    start: date
    months: int
    scale: float = 1.0
    seed: int = 42
    rng: random.Random = field(init=False)
    fake: Faker = field(init=False)
    gl_lines: list[dict] = field(default_factory=list)
    ar_invoices: list[dict] = field(default_factory=list)
    ar_receipts: list[dict] = field(default_factory=list)
    ap_invoices: list[dict] = field(default_factory=list)
    ap_payments: list[dict] = field(default_factory=list)
    dq: dict[str, list] = field(default_factory=dict)
    _journal_seq: int = 0

    def __post_init__(self) -> None:
        self.rng = random.Random(self.seed)
        self.fake = Faker(["hu_HU", "de_DE", "en_GB"])
        Faker.seed(self.seed)
        self.end = month_end(add_months(self.start, self.months - 1))
        self.fx_eur_huf = Decimal("395.00")
        self.dq = {
            "unbalanced_journals": [],
            "unknown_cost_center_lines": [],
            "closed_cost_center_lines": [],
            "closed_period_postings": [],
            "duplicate_ap_invoices": [],
            "unmatched_ar_receipts": [],
        }

    # ---------------- master data ---------------- #

    def build_customers(self, n: int = 120) -> list[dict]:
        rows = []
        for i in range(1, n + 1):
            country = self.rng.choices(["HU", "DE", "AT", "SK", "RO"], [70, 12, 8, 5, 5])[0]
            rows.append(
                {
                    "customer_code": f"C{i:05d}",
                    "customer_name": self.fake.company(),
                    "country_code": country,
                    "currency": "HUF" if country == "HU" else "EUR",
                    "payment_terms_days": self.rng.choice([15, 30, 30, 45, 60]),
                    "credit_limit": money(self.rng.choice([5, 10, 20, 50]) * 1_000_000),
                }
            )
        return rows

    def build_vendors(self, n: int = 60) -> list[dict]:
        rows = []
        for i in range(1, n + 1):
            country = self.rng.choices(["HU", "DE", "AT", "PL"], [75, 12, 8, 5])[0]
            rows.append(
                {
                    "vendor_code": f"V{i:05d}",
                    "vendor_name": self.fake.company(),
                    "country_code": country,
                    "currency": "HUF" if country == "HU" else "EUR",
                    "payment_terms_days": self.rng.choice([8, 15, 30, 30, 45]),
                    "bank_account": self.fake.iban(),
                }
            )
        return rows

    def cost_center_snapshots(self) -> dict[str, list[dict]]:
        """Monthly cost center extracts; managers change now and then (SCD2 input)."""
        managers = {cc[0]: self.fake.name() for cc in COST_CENTERS}
        snapshots = {}
        for m in range(self.months):
            snap_date = add_months(self.start, m)
            if m > 0 and self.rng.random() < 0.15:
                cc = self.rng.choice([c[0] for c in COST_CENTERS])
                managers[cc] = self.fake.name()
            rows = []
            for code, name, dept, _hc, closed_after in COST_CENTERS:
                rows.append(
                    {
                        "cost_center_code": code,
                        "cost_center_name": name,
                        "department": dept,
                        "manager_name": managers[code],
                        "is_active": closed_after is None or m <= closed_after,
                    }
                )
            snapshots[snap_date.strftime("%Y-%m")] = rows
        return snapshots

    def active_cost_centers(self, month_index: int) -> list[str]:
        return [c[0] for c in COST_CENTERS if c[4] is None or month_index <= c[4]]

    # ---------------- journals ---------------- #

    def next_journal_id(self, source: str, posting_date: date) -> str:
        self._journal_seq += 1
        return f"{source}-{posting_date:%Y%m}-{self._journal_seq:07d}"

    def post_journal(
        self,
        source: str,
        posting_date: date,
        document_no: str,
        description: str,
        lines: list[tuple[str, str | None, Decimal, Decimal]],
        currency: str = "HUF",
        fx_rate: Decimal = Decimal("1"),
        created_at: datetime | None = None,
    ) -> str:
        """lines = (account_code, cost_center_code, debit_huf, credit_huf)."""
        journal_id = self.next_journal_id(source, posting_date)
        if created_at is None:
            created_at = datetime.combine(posting_date, datetime.min.time()) + timedelta(
                hours=self.rng.randint(8, 17), minutes=self.rng.randint(0, 59)
            )
        for line_no, (account, cc, debit, credit) in enumerate(lines, start=1):
            amount_huf = debit - credit
            self.gl_lines.append(
                {
                    "journal_id": journal_id,
                    "line_no": line_no,
                    "posting_date": posting_date,
                    "document_no": document_no,
                    "source_system": source,
                    "account_code": account,
                    "cost_center_code": cc,
                    "debit_huf": money(debit),
                    "credit_huf": money(credit),
                    "currency": currency,
                    "amount_tc": money(amount_huf / fx_rate)
                    if currency != "HUF"
                    else money(amount_huf),
                    "description": description,
                    "created_at": created_at,
                }
            )
        return journal_id

    def move_fx(self) -> None:
        drift = Decimal(str(round(self.rng.gauss(0, 2.5), 2)))
        self.fx_eur_huf = max(Decimal("370"), min(Decimal("420"), self.fx_eur_huf + drift))

    # ---------------- business processes ---------------- #

    def opening_balances(self) -> None:
        self.post_journal(
            "MANUAL",
            self.start,
            "OB-001",
            "Opening balances",
            [
                ("3841", None, Decimal("80000000"), Decimal("0")),
                ("1130", None, Decimal("150000000"), Decimal("0")),
                ("2110", None, Decimal("40000000"), Decimal("0")),
                ("4110", None, Decimal("0"), Decimal("270000000")),
            ],
        )

    def ar_month(self, m: int, customers: list[dict]) -> None:
        first = add_months(self.start, m)
        last = month_end(first)
        n = max(1, int(220 * self.scale * self.rng.uniform(0.85, 1.15)))
        for _ in range(n):
            cust = self.rng.choice(customers)
            inv_date = first + timedelta(days=self.rng.randint(0, (last - first).days))
            fx = self.fx_eur_huf if cust["currency"] == "EUR" else Decimal("1")
            net_huf = money(self.rng.lognormvariate(13.0, 0.8))  # median ~440k HUF
            domestic = cust["country_code"] == "HU"
            vat_huf = money(net_huf * VAT_RATE) if domestic else Decimal("0.00")
            gross_huf = net_huf + vat_huf
            inv_no = f"AR{inv_date:%Y}-{len(self.ar_invoices) + 1:07d}"
            self.ar_invoices.append(
                {
                    "invoice_no": inv_no,
                    "customer_code": cust["customer_code"],
                    "invoice_date": inv_date,
                    "due_date": inv_date + timedelta(days=cust["payment_terms_days"]),
                    "currency": cust["currency"],
                    "net_amount_tc": money(net_huf / fx),
                    "vat_amount_tc": money(vat_huf / fx),
                    "gross_amount_tc": money(gross_huf / fx),
                    "fx_rate": fx,
                }
            )
            revenue_account = "9110" if domestic else "9120"
            cogs = money(net_huf * Decimal(str(round(self.rng.uniform(0.55, 0.7), 3))))
            lines = [
                ("3110", None, gross_huf, Decimal("0")),
                (revenue_account, "CC200", Decimal("0"), net_huf),
                ("8140", "CC300", cogs, Decimal("0")),
                ("2110", None, Decimal("0"), cogs),
            ]
            if vat_huf:
                lines.append(("4670", None, Decimal("0"), vat_huf))
            self.post_journal(
                "AR", inv_date, inv_no, f"Customer invoice {inv_no}", lines, cust["currency"], fx
            )

            # receipt: most invoices are paid, some late, some never
            if self.rng.random() < 0.94:
                delay = max(0, int(cust["payment_terms_days"] + self.rng.gauss(3, 12)))
                pay_date = inv_date + timedelta(days=delay)
                if pay_date <= self.end:
                    self.ar_receipts.append(
                        {
                            "receipt_id": f"RC-{len(self.ar_receipts) + 1:07d}",
                            "receipt_date": pay_date,
                            "customer_code": cust["customer_code"],
                            "invoice_no": inv_no,
                            "currency": cust["currency"],
                            "amount_tc": money(gross_huf / fx),
                        }
                    )
                    self.post_journal(
                        "BANK",
                        pay_date,
                        inv_no,
                        f"Receipt for {inv_no}",
                        [
                            ("3841", None, gross_huf, Decimal("0")),
                            ("3110", None, Decimal("0"), gross_huf),
                        ],
                        cust["currency"],
                        fx,
                    )

        # DQ: receipts that cannot be matched to any invoice
        for _ in range(self.rng.randint(0, 2)):
            cust = self.rng.choice(customers)
            rid = f"RC-{len(self.ar_receipts) + 1:07d}"
            bogus = f"AR{first:%Y}-9{self.rng.randint(100000, 999999)}"
            self.ar_receipts.append(
                {
                    "receipt_id": rid,
                    "receipt_date": first + timedelta(days=self.rng.randint(0, 27)),
                    "customer_code": cust["customer_code"],
                    "invoice_no": bogus,
                    "currency": cust["currency"],
                    "amount_tc": money(self.rng.uniform(50_000, 900_000)),
                }
            )
            self.dq["unmatched_ar_receipts"].append(rid)

    def ap_month(self, m: int, vendors: list[dict]) -> None:
        first = add_months(self.start, m)
        last = month_end(first)
        active_ccs = self.active_cost_centers(m)
        accounts, weights = zip(*AP_ACCOUNTS, strict=True)
        n = max(1, int(140 * self.scale * self.rng.uniform(0.85, 1.15)))
        for _ in range(n):
            ven = self.rng.choice(vendors)
            inv_date = first + timedelta(days=self.rng.randint(0, (last - first).days))
            fx = self.fx_eur_huf if ven["currency"] == "EUR" else Decimal("1")
            account = self.rng.choices(accounts, weights)[0]
            cc = None if account == "2110" else self.rng.choice(active_ccs)
            net_huf = money(self.rng.lognormvariate(12.6, 0.9))
            vat_huf = money(net_huf * VAT_RATE) if ven["country_code"] == "HU" else Decimal("0.00")
            gross_huf = net_huf + vat_huf
            vendor_inv_no = f"{ven['vendor_code']}/{inv_date:%y}/{self.rng.randint(1000, 99999)}"
            copies = 2 if self.rng.random() < 0.01 else 1  # DQ: duplicate vendor invoice
            for copy in range(copies):
                doc_no = f"AP{inv_date:%Y}-{len(self.ap_invoices) + 1:07d}"
                self.ap_invoices.append(
                    {
                        "document_no": doc_no,
                        "vendor_code": ven["vendor_code"],
                        "vendor_invoice_no": vendor_inv_no,
                        "invoice_date": inv_date,
                        "due_date": inv_date + timedelta(days=ven["payment_terms_days"]),
                        "currency": ven["currency"],
                        "net_amount_tc": money(net_huf / fx),
                        "vat_amount_tc": money(vat_huf / fx),
                        "gross_amount_tc": money(gross_huf / fx),
                        "fx_rate": fx,
                        "expense_account_code": account,
                        "cost_center_code": cc,
                    }
                )
                if copy == 1:
                    self.dq["duplicate_ap_invoices"].append(doc_no)
                lines = [(account, cc, net_huf, Decimal("0"))]
                if vat_huf:
                    lines.append(("4660", None, vat_huf, Decimal("0")))
                lines.append(("4540", None, Decimal("0"), gross_huf))
                self.post_journal(
                    "AP",
                    inv_date,
                    doc_no,
                    f"Vendor invoice {vendor_inv_no}",
                    lines,
                    ven["currency"],
                    fx,
                )

            if self.rng.random() < 0.97:
                pay_date = inv_date + timedelta(
                    days=ven["payment_terms_days"] - self.rng.randint(0, 3)
                )
                if pay_date <= self.end:
                    self.ap_payments.append(
                        {
                            "payment_id": f"PY-{len(self.ap_payments) + 1:07d}",
                            "payment_date": pay_date,
                            "vendor_code": ven["vendor_code"],
                            "document_no": doc_no,
                            "currency": ven["currency"],
                            "amount_tc": money(gross_huf / fx),
                        }
                    )
                    self.post_journal(
                        "BANK",
                        pay_date,
                        doc_no,
                        f"Payment {vendor_inv_no}",
                        [
                            ("4540", None, gross_huf, Decimal("0")),
                            ("3841", None, Decimal("0"), gross_huf),
                        ],
                        ven["currency"],
                        fx,
                    )

    def payroll_and_depreciation(self, m: int) -> None:
        first = add_months(self.start, m)
        last = month_end(first)
        lines = []
        total_net = Decimal("0")
        for code, _name, _dept, headcount, closed_after in COST_CENTERS:
            if closed_after is not None and m > closed_after:
                continue
            gross = money(
                MONTHLY_GROSS_SALARY * headcount * Decimal(str(self.rng.uniform(0.97, 1.05)))
            )
            social = money(gross * SOCIAL_CONTRIBUTION_RATE)
            lines += [("5410", code, gross, Decimal("0")), ("5610", code, social, Decimal("0"))]
            total_net += gross + social
        lines.append(("4710", None, Decimal("0"), total_net))
        self.post_journal("PAYROLL", last, f"PR-{first:%Y%m}", f"Payroll {first:%Y-%m}", lines)
        pay_day = add_months(first, 1) + timedelta(days=9)
        if pay_day <= self.end:
            self.post_journal(
                "BANK",
                pay_day,
                f"PR-{first:%Y%m}",
                f"Payroll payment {first:%Y-%m}",
                [
                    ("4710", None, total_net, Decimal("0")),
                    ("3841", None, Decimal("0"), total_net),
                ],
            )
        self.post_journal(
            "MANUAL",
            last,
            f"DEP-{first:%Y%m}",
            f"Depreciation {first:%Y-%m}",
            [
                ("5710", "CC300", Decimal("2500000"), Decimal("0")),
                ("1190", None, Decimal("0"), Decimal("2500000")),
            ],
        )

    # ---------------- data quality issues ---------------- #

    def inject_gl_issues(self) -> None:
        journals: dict[str, list[dict]] = {}
        for line in self.gl_lines:
            journals.setdefault(line["journal_id"], []).append(line)
        journal_ids = list(journals)
        pl_lines = [ln for ln in self.gl_lines if ln["cost_center_code"]]

        # 1. unbalanced journals: one line amount slightly changed
        for jid in self.rng.sample(journal_ids, k=max(1, len(journal_ids) // 400)):
            line = journals[jid][0]
            diff = money(self.rng.choice([1, 10, 100, 1000]))
            if line["debit_huf"] > 0:
                line["debit_huf"] += diff
            else:
                line["credit_huf"] += diff
            self.dq["unbalanced_journals"].append(jid)

        # 2. unknown cost center codes
        for line in self.rng.sample(pl_lines, k=max(1, len(pl_lines) // 250)):
            line["cost_center_code"] = "CC999"
            self.dq["unknown_cost_center_lines"].append([line["journal_id"], line["line_no"]])

        # 3. postings to the closed cost center after it was closed
        closed_code, closed_after = next((c[0], c[4]) for c in COST_CENTERS if c[4] is not None)
        closed_from = add_months(self.start, closed_after + 1)
        late = [
            ln
            for ln in pl_lines
            if ln["posting_date"] >= closed_from and ln["cost_center_code"] not in ("CC999",)
        ]
        for line in self.rng.sample(late, k=min(len(late), max(1, len(late) // 300))):
            line["cost_center_code"] = closed_code
            self.dq["closed_cost_center_lines"].append([line["journal_id"], line["line_no"]])

        # 4. postings into a closed period: entered after the close day of the next month
        for jid in self.rng.sample(journal_ids, k=max(1, len(journal_ids) // 500)):
            lines = journals[jid]
            posting = lines[0]["posting_date"]
            entered = datetime.combine(add_months(posting, 1), datetime.min.time()) + timedelta(
                days=CLOSE_DAY + self.rng.randint(1, 15), hours=10
            )
            for line in lines:
                line["created_at"] = entered
            self.dq["closed_period_postings"].append(jid)

    def build_budget(self) -> list[dict]:
        """Monthly budget per cost center for P&L accounts, based on actual averages + noise."""
        totals: dict[tuple[str, str], Decimal] = {}
        for line in self.gl_lines:
            if line["cost_center_code"] and line["account_code"][0] in "5689":
                key = (line["account_code"], line["cost_center_code"])
                totals[key] = totals.get(key, Decimal("0")) + line["debit_huf"] - line["credit_huf"]
        rows = []
        years = sorted({add_months(self.start, m).year for m in range(self.months)})
        for (account, cc), total in totals.items():
            if cc in ("CC999",):
                continue
            avg = total / self.months
            for year in years:
                for month in range(1, 13):
                    factor = Decimal(str(round(self.rng.uniform(0.9, 1.1), 3)))
                    rows.append(
                        {
                            "budget_year": year,
                            "budget_month": month,
                            "account_code": account,
                            "cost_center_code": cc,
                            "amount_huf": money(avg * factor),
                        }
                    )
        return rows

    # ---------------- orchestration ---------------- #

    def run(self) -> dict:
        customers = self.build_customers()
        vendors = self.build_vendors()
        snapshots = self.cost_center_snapshots()
        self.opening_balances()
        for m in range(self.months):
            self.ar_month(m, customers)
            self.ap_month(m, vendors)
            self.payroll_and_depreciation(m)
            self.move_fx()
        self.inject_gl_issues()
        budget = self.build_budget()
        return {
            "customers": customers,
            "vendors": vendors,
            "cost_centers": snapshots,
            "budget": budget,
        }


# --------------------------------------------------------------------------- #
# Parquet writing
# --------------------------------------------------------------------------- #

SCHEMAS = {
    "chart_of_accounts": pa.schema(
        [
            ("account_code", pa.string()),
            ("account_name", pa.string()),
            ("account_type", pa.string()),
            ("parent_account_code", pa.string()),
        ]
    ),
    "customers": pa.schema(
        [
            ("customer_code", pa.string()),
            ("customer_name", pa.string()),
            ("country_code", pa.string()),
            ("currency", pa.string()),
            ("payment_terms_days", pa.int16()),
            ("credit_limit", MONEY),
        ]
    ),
    "vendors": pa.schema(
        [
            ("vendor_code", pa.string()),
            ("vendor_name", pa.string()),
            ("country_code", pa.string()),
            ("currency", pa.string()),
            ("payment_terms_days", pa.int16()),
            ("bank_account", pa.string()),
        ]
    ),
    "budget": pa.schema(
        [
            ("budget_year", pa.int16()),
            ("budget_month", pa.int8()),
            ("account_code", pa.string()),
            ("cost_center_code", pa.string()),
            ("amount_huf", MONEY),
        ]
    ),
    "cost_centers": pa.schema(
        [
            ("cost_center_code", pa.string()),
            ("cost_center_name", pa.string()),
            ("department", pa.string()),
            ("manager_name", pa.string()),
            ("is_active", pa.bool_()),
        ]
    ),
    "gl_journal_lines": pa.schema(
        [
            ("journal_id", pa.string()),
            ("line_no", pa.int16()),
            ("posting_date", pa.date32()),
            ("document_no", pa.string()),
            ("source_system", pa.string()),
            ("account_code", pa.string()),
            ("cost_center_code", pa.string()),
            ("debit_huf", MONEY),
            ("credit_huf", MONEY),
            ("currency", pa.string()),
            ("amount_tc", MONEY),
            ("description", pa.string()),
            ("created_at", pa.timestamp("ms")),
        ]
    ),
    "ar_invoices": pa.schema(
        [
            ("invoice_no", pa.string()),
            ("customer_code", pa.string()),
            ("invoice_date", pa.date32()),
            ("due_date", pa.date32()),
            ("currency", pa.string()),
            ("net_amount_tc", MONEY),
            ("vat_amount_tc", MONEY),
            ("gross_amount_tc", MONEY),
            ("fx_rate", pa.decimal128(12, 4)),
        ]
    ),
    "ar_receipts": pa.schema(
        [
            ("receipt_id", pa.string()),
            ("receipt_date", pa.date32()),
            ("customer_code", pa.string()),
            ("invoice_no", pa.string()),
            ("currency", pa.string()),
            ("amount_tc", MONEY),
        ]
    ),
    "ap_invoices": pa.schema(
        [
            ("document_no", pa.string()),
            ("vendor_code", pa.string()),
            ("vendor_invoice_no", pa.string()),
            ("invoice_date", pa.date32()),
            ("due_date", pa.date32()),
            ("currency", pa.string()),
            ("net_amount_tc", MONEY),
            ("vat_amount_tc", MONEY),
            ("gross_amount_tc", MONEY),
            ("fx_rate", pa.decimal128(12, 4)),
            ("expense_account_code", pa.string()),
            ("cost_center_code", pa.string()),
        ]
    ),
    "ap_payments": pa.schema(
        [
            ("payment_id", pa.string()),
            ("payment_date", pa.date32()),
            ("vendor_code", pa.string()),
            ("document_no", pa.string()),
            ("currency", pa.string()),
            ("amount_tc", MONEY),
        ]
    ),
}

PARTITION_DATE = {
    "gl_journal_lines": "posting_date",
    "ar_invoices": "invoice_date",
    "ar_receipts": "receipt_date",
    "ap_invoices": "invoice_date",
    "ap_payments": "payment_date",
}


def write_table(rows: list[dict], schema: pa.Schema, path: Path) -> int:
    path.parent.mkdir(parents=True, exist_ok=True)
    table = pa.Table.from_pylist(rows, schema=schema)
    pq.write_table(table, path, compression="snappy")
    return table.num_rows


def write_monthly(rows: list[dict], name: str, out_dir: Path) -> int:
    """Write one Parquet file per month: <name>/year=YYYY/month=MM/part.parquet."""
    by_month: dict[tuple[int, int], list[dict]] = {}
    for row in rows:
        d = row[PARTITION_DATE[name]]
        by_month.setdefault((d.year, d.month), []).append(row)
    total = 0
    for (year, month), month_rows in sorted(by_month.items()):
        path = out_dir / name / f"year={year}" / f"month={month:02d}" / "part.parquet"
        total += write_table(month_rows, SCHEMAS[name], path)
    return total


def generate(start: date, months: int, out_dir: Path, scale: float = 1.0, seed: int = 42) -> dict:
    """Generate all source extracts and return row counts per dataset."""
    gen = FinanceDataGenerator(start=start, months=months, scale=scale, seed=seed)
    master = gen.run()
    counts = {}

    coa = [
        dict(zip(SCHEMAS["chart_of_accounts"].names, row, strict=True)) for row in CHART_OF_ACCOUNTS
    ]
    counts["chart_of_accounts"] = write_table(
        coa, SCHEMAS["chart_of_accounts"], out_dir / "master" / "chart_of_accounts.parquet"
    )
    for name in ("customers", "vendors", "budget"):
        counts[name] = write_table(
            master[name], SCHEMAS[name], out_dir / "master" / f"{name}.parquet"
        )

    counts["cost_centers"] = 0
    for snap, rows in master["cost_centers"].items():
        path = out_dir / "cost_centers" / f"snapshot={snap}" / "cost_centers.parquet"
        counts["cost_centers"] += write_table(rows, SCHEMAS["cost_centers"], path)

    transactions = {
        "gl_journal_lines": gen.gl_lines,
        "ar_invoices": gen.ar_invoices,
        "ar_receipts": gen.ar_receipts,
        "ap_invoices": gen.ap_invoices,
        "ap_payments": gen.ap_payments,
    }
    for name, rows in transactions.items():
        counts[name] = write_monthly(rows, name, out_dir)

    manifest = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "start": start.isoformat(),
        "months": months,
        "scale": scale,
        "seed": seed,
        "row_counts": counts,
        "data_quality_issues": {k: len(v) for k, v in gen.dq.items()},
        "data_quality_details": gen.dq,
    }
    (out_dir / "dq_manifest.json").write_text(json.dumps(manifest, indent=2, default=str))
    return manifest