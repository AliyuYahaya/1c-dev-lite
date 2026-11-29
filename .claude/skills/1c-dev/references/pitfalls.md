# Rules and pitfalls (read before writing any code)

General 1C:Enterprise rules from code reviews and the platform's own behaviour. **[std]** = standard platform
behaviour; **[std #NNN]** = a numbered 1C development standard. Each pitfall gives the wrong way and the right way.
When an answer touches one of these areas, apply the rule without being asked, and mention it in one line
("Pitfall: …").

## A. Working from a brief
1. **The brief beats your assumptions.** If the brief states a name, type or rule, use exactly that, even if a guess
   looks more convenient.
2. **Don't invent objects.** If an object or attribute is not in the brief or the configuration, say "new: create it"
   or ask. Never write code against a name you made up as if it already exists.
3. **Write every assumption out**: what you assumed, why, the alternative, and what breaks if it is wrong. Mark the
   spot in code with `// Assumption: <short>`.

## B. Language and conventions
4. **Tabs**, never spaces. Lines ≤ 120 characters. English keywords only unless the configuration is Russian.
   Comments one line, explaining intent. No commented-out code.
5. **There is no Time type.** For a time of day use `Date` with *Date content = Time*. Compare times by building a
   full `DateTime` or using `Hour()`/`Minute()`. **[std]**
6. **Initialise variables before passing them as out-parameters.** `Value = Undefined;` then `GetData(Key, Value);`.
   An undeclared variable passed by reference is a compile error. **[std]**
7. `Null` (from a query LEFT JOIN miss) is not `Undefined`. Use `ISNULL(Field, Default)` in the query, or compare
   with `Null` in code. **[std]**
8. **Never leave `Except` empty** — it hides failures. Log with
   `WriteLogEvent(…, DetailErrorDescription(ErrorInfo()))` and return or raise a clear message. Don't show
   `DetailErrorDescription` to end users or API clients.

## C. Queries
9. **`SELECT TOP n`**, not `FIRST` (`FIRST` is not a 1C query keyword).
10. Inside BSL the query is a string: **double the quotes** of string literals (`""Free""`) and start continuation
    lines with `|`.
11. **No queries inside loops.** Fetch everything in one query (or a batch with temporary tables), then loop over the
    result.
12. **Filter virtual tables in their parameters** (`Balance(&Date, Warehouse = &Warehouse)`), not in `WHERE`.
13. **LEFT JOIN + right-table filter:** a condition on the right table in `WHERE` drops the unmatched rows and turns
    the LEFT JOIN into an INNER JOIN. Put such conditions in `ON`, or allow `IS NULL` explicitly.
14. **Query text is not checked by Designer, `/CheckModules` or BSL LS.** A wrong field, alias or clause only fails
    when the query runs. Check every field path against the metadata and run each query once against a test infobase.

## D. Client, server and forms
15. **No database access from `&AtClient` code.** No `Enums.X.Y`, no `Catalogs.X`, no `Ref.Attribute` on the client.
    Use `PredefinedValue("Enum.Statuses.Completed")`, or an `&AtServerNoContext` function for attribute values. **[std]**
16. **No modal dialogs.** `DoQueryBox`/`DoMessageBox`/`OpenFormModal` fail in the web client. Use `ShowQueryBox` /
    `ShowMessageBox` / `OpenForm` with a `NotifyDescription` callback. **[std]**
17. **Few server calls.** One `&AtServer` call per user action; use `&AtServerNoContext` when the form data is not
    needed.

## E. Writing data
18. **Rules belong in the object module** (`FillCheckProcessing`, `BeforeWrite`, `Posting`), not only in the form:
    data can arrive from code, exchange or the API.
19. **Posting:** set `RegisterRecords.X.Write = True` and add records. The platform deletes the old records on repost;
    never delete them by hand.
20. **Check-then-write needs a managed lock** (availability, duplicates, stock): in `Posting`, take `New DataLock`
    with `DataLockMode.Exclusive` on the key values **before** re-checking. **[std]**
21. **Transactions have one owner.** `Posting`/`Write` already run in a transaction — don't call `BeginTransaction()`
    there. Where you own one: `RollbackTransaction()` is the **first** statement in `Except`, and every
    `RollbackTransaction` pairs with a `BeginTransaction` in the same procedure.

## F. HTTP services and integration
22. **JSON responses:** `Response.SetBodyFromString(Text, TextEncoding.UTF8, ByteOrderMarkUsage.DontUse)` with header
    `Content-Type: application/json; charset=utf-8`. Without `DontUse`, a BOM can break JSON clients. **[std]**
23. **Validate input:** missing → 400; malformed UUID → 400; not found → 404; duplicate → 409; unexpected → 500 with a
    short message (details to the event log). Keep one error shape.
24. **Secrets don't ship:** an API key stored in a constant travels inside every `.dt` backup and `.cf`. Clear it
    before exporting deliverables (or use SSL secure storage), and say so.

## G. Extensions
25. **Extension first.** Change a vendor configuration (on support) through a configuration extension with a prefix,
    not by editing the main configuration. Say when something can't be done in an extension.
26. **Extensions can't change register structure.** To store extra data per posting, add an **own** register in the
    extension with the adopted document as a recorder.
27. **Annotations:** procedures take `&Before`, `&After`, `&Around`, `&ChangeAndValidate`; functions only `&Around`
    and `&ChangeAndValidate`. Call `ProceedWithCall(...)` inside `&Around` to run the original.
28. **Deleting an extension deletes its data** (own objects, added attributes). Disable instead when testing.

Source: code reviews and standard platform behaviour.

---
*1c-dev (lite) · © 2026 AliyuYahaya · github.com/AliyuYahaya/1c-dev-lite*
