// Cove v2 data model. TypeScript types used as the spec; use them as they are or port them to your language.
// Money is whole rupees as integers (no paise). Dates are ISO strings: 'YYYY-MM-DD'; months 'YYYY-MM'; times 'HH:mm' (24h).
// Every record carries Meta so two phones can sync through Google Drive without losing edits (see 04-data-move/drive-layout.md).

export type ID = string;            // uuid v4 or a time-based id; never reuse
export type ISODate = string;       // '2026-10-21'
export type ISOMonth = string;      // '2026-10'
export type Time = string;          // '21:40'
export type Rupees = number;        // integer
export type PersonRef = ID | 'both';

export interface Meta {
  id: ID;
  createdAt: string;                // ISO timestamp
  createdBy: ID;                    // person id
  updatedAt: string;                // ISO timestamp; last write wins per record
  updatedBy: ID;
  deleted?: boolean;                // soft delete so the other phone learns about it; purge after 30 days
}

// ---------- the home and its people ----------
export interface Nest {
  id: ID; name: string;                           // 'The Nest'
  members: Person[];                              // 1 or 2
  invite?: { code: string; link: string; expiresAt: string; usedAt?: string }; // 7 days, single use
  monthStartsOn: number;                          // 1 by default
  currency: 'INR';
  schemaVersion: 2;
}
export interface Person { id: ID; name: string; photo?: DriveFileRef; joinedAt: string; googleAccount: string; }
export interface DriveFileRef { driveFileId: string; mimeType: string; name?: string; }

// ---------- money ----------
export interface Category extends Meta { name: string; color: string; budget?: Rupees; order: number; }   // Groceries #A98822 …

export interface Budget extends Meta {
  month: ISOMonth | 'default';                    // 'default' repeats every month; a month record overrides it
  amount: Rupees;                                 // 50000
  warnAt: number;                                 // 0.8 = warn at 80% spent
}

export interface Spend extends Meta {
  date: ISODate; time?: Time;
  name: string;                                   // 'Toit' · the note when one is typed, else the category name
  categoryId: ID;
  amount: Rupees;
  paidBy: ID;                                     // person who paid
  forWhom: PersonRef;                             // 'both' splits evenly in the Who spent view
  paidWith?: string;                              // 'UPI' | 'Cash' | account id
  note?: string;
  receipt?: DriveFileRef;
}

export type IncomeCategory = 'Salary' | 'Freelance' | 'Rent received' | 'Bonus' | 'Interest' | 'Gift' | string;
export interface Income extends Meta {
  kind: 'monthly' | 'one-time';
  name: string;                                   // 'Salary' · 'Logo for Ria’s café'
  category: IncomeCategory;
  from?: string;                                  // 'Studio Nine'
  amount: Rupees;
  personId: ID;
  dayOfMonth?: number;                            // monthly: payday (1)
  date?: ISODate;                                 // one-time: the day it came in, or the day it's expected
  expected?: boolean;                             // one-time money still on the way (not counted until it lands)
  marked: 'auto' | 'tick';                        // Auto, on the day · I'll tick it
  intoAccountId?: ID;
  startsOn?: ISODate; endsOn?: ISODate;           // a raise = end the old record, start a new one; past months keep what came in
}

export interface Bill extends Meta {
  kind: 'monthly-bill' | 'subscription';
  name: string; category: string;                 // Rent, Home, Internet, Phone, Car, Insurance, Pets · Streaming, Music, Cloud, Software, Shopping, Fitness
  amount: Rupees;
  repeats: 'monthly' | 'yearly';
  dueDay: number;                                 // day of month
  renewMonth?: number;                            // yearly: 1-12 (set aside amount/12 a month)
  how: 'auto' | 'by-you';
  owner: PersonRef;                               // who pays; 'both' = split
  paidFromAccountId?: ID;
  lastCheckedOn?: ISODate;                        // "Still using Cult gym?" every three months
  endedOn?: ISODate;
}
export interface BillPayment extends Meta { billId: ID; month: ISOMonth; paidOn: ISODate; amount: Rupees; by: ID; }

export interface Loan extends Meta {
  name: string;                                   // 'Wedding loan'
  type: 'Bank loan' | 'Card EMI' | 'Merchant EMI';
  lender: string;                                 // 'Cred' · 'Amex card' · 'Pepperfry'
  emi: Rupees;                                    // 25201
  totalEmis: number;                              // 48
  firstEmiMonth: ISOMonth;                        // EMIs left and the end month are worked out from this
  dueDay: number;
  how: 'auto' | 'by-you';
  owner: PersonRef;
  cardAccountId?: ID;                             // card EMIs ride on the card's statement
  interestRate?: number;                          // optional, % a year; needed for "costliest first" and interest saved
  boughtFor?: Rupees;                             // merchant / card EMI: the price
  closedOn?: ISODate; closedAmount?: Rupees;      // marked closed early by hand
}
export interface LoanPayment extends Meta { loanId: ID; month: ISOMonth; paidOn: ISODate; amount: Rupees; extra?: boolean; }

export type HoldingKind = 'Mutual funds' | 'Fixed deposits' | 'Gold' | 'Stocks' | 'PPF' | 'EPF' | 'NPS' | 'Savings account' | string;
export interface Holding extends Meta {             // one row per kind, totals are enough
  kind: HoldingKind;
  where?: string;                                 // 'Groww'
  putIn: Rupees;                                  // sum of what went in (exact)
  worthNow?: Rupees;                              // typed in, optional, monthly
  valuesAsOf?: ISODate;                           // 'Values from 1 Oct'
}

export interface Goal extends Meta {
  name: string;                                   // 'Amma & Appa’s gift'
  target: Rupees;
  by: ISOMonth;
  photo?: DriveFileRef;
  owner: PersonRef;
  isEmergencyFund?: boolean;                      // sized to 3 months of essentials
  reachedOn?: ISODate; usedOn?: ISODate;          // 'Mark it used' closes it
}

export interface SavingPlan extends Meta {          // the + → Saving form
  kind: 'SIP' | 'one-time';
  amount: Rupees;
  dayOfMonth?: number;                            // SIP
  date?: ISODate;                                 // one-time
  startsOn?: ISODate;
  goalId?: ID;                                    // optional, 'No goal' first
  holdingKind: HoldingKind;
  fundName?: string;                              // optional
  how: 'auto' | 'by-you';
  owner: PersonRef;
  stoppedOn?: ISODate;
}
export interface SavingEntry extends Meta {         // each time money actually went in (or was skipped)
  planId?: ID; goalId?: ID; holdingKind: HoldingKind;
  date: ISODate; amount: Rupees;
  state: 'put-in' | 'skipped' | 'missed';
}

export interface Account extends Meta {
  kind: 'bank' | 'card';
  nickname: string;                               // 'HDFC Regalia' · 'Bank'
  last4: string;                                  // never the full number
  owner: ID;
  statementDay?: number; payDay?: number;         // cards
  lastStatement?: { month: ISOMonth; amount: Rupees; checked: 'matches' | 'off' | null };
}

// ---------- time ----------
export interface Plan extends Meta {
  name: string; date: ISODate; start?: Time; end?: Time; allDay?: boolean;
  who: PersonRef;
  kind: 'plan' | 'big-day';                       // big day = birthday, anniversary, festival, trip
  repeats?: 'yearly' | 'weekly' | 'monthly';
  ask?: { from: ID; to: ID; state: 'asked' | 'in' | 'not-this-time' };   // "Ancy asked you"
}

export interface Routine extends Meta {
  name: string;                                   // 'Lyla and Cabo’s dinner'
  repeats: 'every-day' | 'some-days' | 'every-week' | 'every-month';
  days?: number[];                                // 1 = Mon … 7 = Sun, for some-days / every-week
  time?: Time; minutes?: number;
  owner: PersonRef;                               // one owner each, "from noticing to done"
  remind: boolean;
  handOver?: { to: ID; from: ISODate; justOnce: boolean };
  serviceBillId?: ID;                             // time bought: the cook, house help
}
export interface RoutineDone extends Meta { routineId: ID; date: ISODate; by: ID; }

export interface Habit extends Meta {
  name: string;
  cadence: 'daily' | 'weekdays' | 'custom-days' | 'times-a-week';
  days?: number[]; timesAWeek?: number;
  partOfDay: 'morning' | 'evening' | 'night';
  withPartner: boolean;
  owner: ID;
  startsOn: ISODate;
}
export interface HabitCheck extends Meta { habitId: ID; date: ISODate; done: boolean; restDay?: boolean; }

export interface TodoList extends Meta { name: string; order: number; }      // General, Groceries, Goa packing
export interface Todo extends Meta { listId: ID; text: string; doneOn?: ISODate; doneBy?: ID; }

export interface MoodEntry extends Meta {           // private to its person unless shared
  personId: ID; date: ISODate;
  level: 1 | 2 | 3 | 4 | 5;                       // Low, Meh, Okay, Good, Great
  feelings: string[];
  line?: string; photo?: DriveFileRef;
  goodThings: [string?, string?, string?];
  sharedWithPartner: boolean;                     // default true for level + feelings; the line is private unless shared
}

export interface Folder extends Meta { name: string; order: number; }       // IDs, Insurance, Education, Medical, Work, Home, Vehicle, Warranties
export interface Document extends Meta {
  name: string; folderId: ID;
  files: DriveFileRef[];
  owner: ID;
  visibleTo: 'both' | 'just-me';                  // private papers live in the owner's own Drive space
  endsOn?: ISODate; renewsOn?: ISODate;           // become reminders
  details?: Record<string, string>;              // policy number, insurer…
}

// ---------- per person ----------
export interface PersonSettings extends Meta {
  personId: ID;
  homeWidgets: Array<'spent' | 'bills' | 'nextPlan' | 'streak' | 'gallery' | 'bigDays' | 'goal' | 'todoWide' | 'loanFree' | 'savings' | 'moneyLeft'>;
  reminders: { endOfDay?: Time; billsDaysBefore: number; savings: boolean };
  dayOneDone: Record<string, boolean>;            // which day-one steps were tapped
}
