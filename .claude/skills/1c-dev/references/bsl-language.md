# BSL (1C:Enterprise 8.3) Language Cheat-Sheet

A short reference to check while writing English-syntax 1C code. It covers coding and naming
conventions, metadata basics, core syntax, collections, module types, object events and
debugging.

---

## 1. Coding conventions (rules)

**Module text**
- Write one statement per line. Several similar assignments may share a line.
- Indent nested lines with one **Tab**. These stay at column 0: `Procedure`/`EndProcedure`,
  `Function`/`EndFunction`, method header comments, module `Var` declarations, main-program
  statements, compilation directives (`&AtServer` ...), and preprocessor lines (`#Region`, `#If`).
- Keep lines at 120 characters or less. Split longer lines.
- Do not use non-breaking spaces, en dashes or em dashes. Use only the plain ASCII minus.
- Remove unused procedures and functions.
- Do not leave commented-out code, debug code, TODO/MRG notes or author names in the module.
- Put short comments at the end of the line. Put long comments, or comments about a block,
  on their own line above the code.
- Always end statements with `;`, even the last one in a block. It is optional there, but you
  avoid errors when you add code later.

**Variable names**
- Use domain terms that show the variable's role. Use CamelCase with no spaces, and capitalize
  every word, including one-letter words (`ProductInStock`, `IsAPerson`).
- Do not start a name with `_`. Do not use one-letter names, except for loop counters.

**Procedure / function names**
- Name a procedure with a verb for what it does (`FillTotals`, `CheckDates`).
- Name a function for the value it returns (`DocumentTotal`, `CustomerDebt`). A function that
  creates something should have `New` in its name (`NewCustomerStructure`).
- Do not describe the parameters or the return value in a procedure name. If a method is hard
  to name, its design is probably wrong.

**Parameters**
- Use the same naming rules as for variables. Order parameters from general to specific.
- Put optional parameters (with defaults) after required ones. Use at most 7 parameters, and at
  most 3 optional ones. To pass more, group them in a `Structure` or split the function.
- Do not nest function calls inside the argument list.
- Pass every required parameter. A skipped parameter becomes `Undefined`. If `Undefined` is a
  valid value, pass it explicitly or make it the default (`Param = Undefined`).

## 2. Metadata naming conventions (rules)

- Every object, attribute, tabular section, dimension and resource needs a **synonym**. The
  synonym is the user-facing name. Make it meaningful and do not abbreviate it. Common short
  forms (VAT, Ref.) are OK.
- Standard attributes also need meaningful synonyms. For example, give `Owner` the synonym
  "File folder", not "Owner". Give `Description` the synonym "Full name" where that fits.
- Build the **name** from the synonym: remove spaces and illegal characters, and capitalize each
  word. "Additional Attributes and Info Sets" becomes `AdditionalAttributesAndInfoSets`.
  Names have at most 80 characters, cannot start with a digit, and cannot contain special
  characters.
- Developer comments start with a capital letter. Use a full stop only after abbreviations.

| Object kind | Rule | Example |
|---|---|---|
| Catalog | plural noun | `Products`, `Contractors` |
| Document | singular noun naming the process | `Sales`, `GoodsReceipt` |
| Document journal | plural | `WarehouseDocuments` |
| Enumeration | plural | `VIPStatuses`, `PaymentMethods` |
| Information / accumulation register | plural, describes the contents | `Prices`, `GoodsBalances` |
| Chart of characteristic types | plural noun | `AdditionalAttributes` |
| Chart of accounts | singular noun | `Accounting` |
| Business process / task | singular noun | `Approval` |
| Report | noun | `SalesAnalysis` |
| Data processor ("handler") | noun. An opening command uses the same name. | `DataImport` |
| Common form / common template | noun | |
| Common command | the object it opens (navigation/command panel), else a verb | |
| Event subscription | verb for the action | `CheckDocumentDate` |
| Scheduled job | singular noun | |
| Filter criterion | plural, the objects it filters | |
| Role | job title (`Accountant`) or allowed action (`ReadPrices`) | |
| Constant | the related object. Boolean constant: verb (`UseWarehouses`). For a functional option: same name as the option. | `CompanyName` |
| Web service | English nouns only | |

## 3. Metadata basics (for the code that uses them)

- **Metadata class** (Catalogs, Documents, Registers ...) is used to create a **metadata object**
  (e.g. `Document.Sales`), which in turn has **data objects** (Sales No. 00000001).
- **Constant**: stores one value that users can change. In code: `Constants.CompanyName.Get()` /
  `.Set(Value)`.
- **Catalog**: a list of reference data of one kind. Standard attributes: `Ref`, `Code`,
  `Description`, `Owner` (subordination), `Parent` (hierarchy), `IsFolder`, `DeletionMark`,
  `Predefined`, `PredefinedDataName`. You cannot rename standard attributes or change their type,
  only their synonym and some settings.
- **Common attribute**: one definition that you turn on for several objects.
- **Hierarchy**: either "Folder and item" (folders are only groups and cannot be picked in
  documents) or "Item" (any item can be a parent). You can also set a level limit.
- **Subordination**: set the Owner catalogs. For example, `Contracts` owned by `Contractors`
  filters each contractor's contracts.
- **Predefined items**: created in Designer and accessed by `Name`, e.g.
  `Catalogs.Contractors.VIPContractor`. Create them before regular items, or
  reserve codes for them, because their codes can clash with regular items.
- **Tabular section**: a table of rows inside an object, with its own attributes, e.g.
  `ProductList` (`Product`, `Quantity`, `Price`, `Amount`).
- **Enumeration**: a fixed list of values defined only in Designer. Attribute type
  `EnumRef.VIPStatuses`. Value in code: `Enums.VIPStatuses.VIP`.
- **Document**: an event tied to a time. Standard `Date` and `Number`. Three states: written
  (saved), posted (makes register records), marked for deletion.

---

## 4. Keyword table (English / Russian)

| English | Russian | | English | Russian |
|---|---|---|---|---|
| `Procedure` / `EndProcedure` | `Процедура` / `КонецПроцедуры` | | `Var` | `Перем` |
| `Function` / `EndFunction` | `Функция` / `КонецФункции` | | `Export` | `Экспорт` |
| `Return` | `Возврат` | | `Val` | `Знач` |
| `If` / `Then` | `Если` / `Тогда` | | `New` | `Новый` |
| `ElsIf` / `Else` / `EndIf` | `ИначеЕсли` / `Иначе` / `КонецЕсли` | | `AND` / `OR` / `NOT` | `И` / `ИЛИ` / `НЕ` |
| `For` / `To` / `Do` | `Для` / `По` / `Цикл` | | `True` / `False` | `Истина` / `Ложь` |
| `For Each` / `In` | `Для Каждого` / `Из` | | `Undefined` / `Null` | `Неопределено` / `Null` |
| `While` | `Пока` | | `ThisObject` | `ЭтотОбъект` |
| `EndDo` | `КонецЦикла` | | `Message()` | `Сообщить()` |
| `Break` / `Continue` | `Прервать` / `Продолжить` | | `#Region` / `#EndRegion` | `#Область` / `#КонецОбласти` |
| `Try` / `Except` / `EndTry` | `Попытка` / `Исключение` / `КонецПопытки` | | `&AtClient` / `&AtServer` | `&НаКлиенте` / `&НаСервере` |
| `Raise` | `ВызватьИсключение` | | `&AtServerNoContext` | `&НаСервереБезКонтекста` |
| `Goto ~Label:` (avoid) | `Перейти` | | `&AtClientAtServerNoContext` | `&НаКлиентеНаСервереБезКонтекста` |

Keywords are not case-sensitive (`EndIf`, `Endif` and `ENDIF` all work). Use the CamelCase forms.

---

## 5. Basic syntax

```bsl
// Comment: from // to the end of the line. There are no block comments.
Message("Hello, World!");        // statements end with ;
Var FirstNumber;                  // explicit declaration (optional for locals)
FirstNumber = 9;                  // = is assignment here...
If FirstNumber = 9 Then           // ...and comparison in a condition
EndIf;
```

- BSL is **dynamically typed**. A variable takes the type of the last value assigned to it. A
  variable with no value is `Undefined`.
- Comparison: `=`, `<>`, `>`, `>=`, `<`, `<=`. Each returns a Boolean.
- Arithmetic: `+ - * /` and `%` (remainder: `5 % 3` = 2). `+` also joins strings.
- Logic: `AND`, `OR`, `NOT`. Precedence is NOT > AND > OR. Use parentheses when you mix them.
  Evaluation is short-circuit (`A AND B` skips B when A is False).
- `.` accesses attributes and methods: `TabSecLine.Amount`, `Array.Count()`.
- Designer keys: Ctrl+Space for context hints, Ctrl+F7 for syntax check (also run on
  configuration update), Ctrl+Alt+P for the list of procedures. Help > Syntax Assistant is the
  built-in reference for the language.

## 6. Conditionals

```bsl
If FirstNumber >= 8 AND FirstNumber <= 10 Then
	Message("In range 8..10");
ElsIf FirstNumber < 8 OR FirstNumber > 10 Then
	Message("Out of range");
Else
	Message("Never here");
EndIf;

If NOT FirstNumber < 20 Then          // same as FirstNumber >= 20
	Message("Too big");
EndIf;
```
- `ElsIf` and `Else` are optional. You can add as many `ElsIf` branches as you need.
- Ternary expression: `Result = ?(Quantity > 0, "In stock", "Out of stock");`
  Russian form: `?(Условие, А, Б)`. It is evaluated lazily. Keep it short and do not nest it.

## 7. Loops

```bsl
// For: the counter moves from start to end with step +1 (both ends included)
For Counter = 3 To 10 Do
	If Counter = 7 Then
		Continue;        // go to the next iteration
	EndIf;
	Message(Counter);
	If Counter = 9 Then
		Break;           // leave the loop
	EndIf;
EndDo;                   // prints 3 4 5 6 8 9

// While: runs while the condition is True
Number = 1;
While Number * Number <= 999 Do
	Number = Number + 1;
EndDo;
Message(Number - 1);     // 31

// For Each: goes through any collection (array, structure, map, tabular section, ...)
For Each TabSecLine In ProductList Do
	TabSecLine.Amount = TabSecLine.Price * TabSecLine.Quantity;
EndDo;
```
- There is no step clause and no `Do...Until`. To count down or use another step, use `While`.
  To go backwards by index:
  `For Index = 0 To Arr.UBound() Do` ... or walk `Arr.Count() - 1` down to 0 with `While`.
- Every loop must end. An endless loop passes the syntax check and freezes the session.
- Some references show `[Abort;]` in the For Each syntax. The actual keyword is **`Break`**.
- Do not delete items from a collection inside a `For Each` over the same collection.
  Walk the indexes backwards instead.

## 8. Procedures and functions (methods)

```bsl
// Procedure: does work and returns nothing
Procedure ShowRange(LowerBound, UpperBound, Val Value = 0) Export
	If Value >= LowerBound AND Value <= UpperBound Then
		Message("In range " + LowerBound + " to " + UpperBound);
		Return;                       // optional early exit, no value
	EndIf;
	Message("Out of range");
EndProcedure

// Function: must return a value on every path
Function RangeDescription(Value, LowerBound, UpperBound)
	If Value >= LowerBound AND Value <= UpperBound Then
		Return "In range";
	EndIf;
	Return "Out of range";            // a path with no Return gives Undefined
EndFunction

ShowRange(30, 40, 20);                // a call needs () even with no arguments
Message(RangeDescription(20, 30, 40));
```
- Procedures and functions together are **methods**. A function returns a value through
  `Return <expr>;`. A procedure uses only `Return;`. Code after `Return` does not run.
- `EndProcedure` / `EndFunction` take **no** semicolon. A call ends with `;`.
- `Export` makes the method callable from other modules (in a common module: from anywhere,
  as `ModuleName.Method()`).
- Default values: `Param = 10`. Put parameters with defaults last. A caller can omit trailing
  optional arguments, or skip one with `Proc(1, , 3)`.
- **Formal** parameters are the names in the method declaration. **Actual** parameters are the
  values the caller passes. Formal parameters exist only while the call runs.
- **By reference (the default)**: if the method assigns to the parameter, the caller's variable
  changes.
- **`Val` (by value)**: the method works on a copy, and the caller's variable does not change.
  For arrays, structures and objects, `Val` copies only the *reference*. Changes made through
  the parameter's methods (`Add`, `Insert`, setting attributes) are still visible to the caller.
  To protect a collection, pass a copy of it.
- A method must be declared above the main program section. Within the methods section,
  declaration order does not matter.

## 9. Variable scope and module structure

A module has three sections, in this order, and each is optional:

```bsl
// 1. Module variables (global to this module)
Var FirstNumber;
Var Counter Export;            // Export module variable: visible from outside (object modules)

// 2. Procedures and functions
Procedure SetFirstNumber()
	FirstNumber = 10;          // assigns the module variable
	LocalValue = 5;            // local: exists only during this call
EndProcedure

// 3. Main program: runs when the module loads
//    (application start for the application module, object creation for an object module)
FirstNumber = 20;
SetFirstNumber();
Message(FirstNumber);          // 10
```
- A variable you assign first inside a method is **local** to that method. A module variable
  must be declared with `Var` in section 1 so that methods can see it. A variable first assigned
  in the main program is local to the main program, so methods cannot see it and the syntax
  check reports "variable not defined".
- If a method creates a local variable with the same name as a module variable, the local one
  hides the module one inside that method. In practice, declare `Var Name;` in the
  method to make it local without question.
- Keep module variables to a minimum. They stay in memory while the module is alive.
  Common modules cannot have module variables.

**Regions** (`#Region` is a preprocessor instruction and has no effect at run time). They
group code for folding and navigation, and are standard practice in 1C:
```bsl
#Region Variables
#EndRegion

#Region EventHandlers
Procedure BeforeWrite(Cancel, WriteMode, PostingMode)
EndProcedure
#EndRegion

#Region Private
#EndRegion
```
Common region names in standard configurations: `Public`, `Internal`, `EventHandlers`,
`FormEventHandlers`, `FormCommandsEventHandlers`, `Private`, `Variables`, `Initialize`.

**Preprocessor conditions**: `#If Server Then ... #EndIf`,
`#If Server OR ThickClientOrdinaryApplication OR ExternalConnection Then`.

## 10. Error handling

```bsl
Try
	Result = 10 / Divisor;
Except
	Message("Calculation failed: " + ErrorDescription());
	// Raise;                 // re-raise the same error
EndTry;

If Quantity <= 0 Then
	Raise "Quantity must be positive";   // raise your own error
EndIf;
```
- In object event handlers, prefer `Cancel = True;` plus a message over raising an exception.
- `ErrorInfo()` returns a structured error. `DetailErrorDescription(ErrorInfo())` gives the full
  text, for example for the event log.

---

## 11. Primitive types and literals

| Type | Literal / notes |
|---|---|
| `String` | `"Hello"`. Write a quote inside a string as `""`. Multi-line literal: continue lines that start with `|`. |
| `Number` | `4.5`. The decimal point is `.`. One type covers integers and decimals. |
| `Date` | `'20240117'` or `'20240117103000'` (YYYYMMDD[hhmmss] in single quotes). Always holds date **and** time. Empty date `'00010101'`. |
| `Boolean` | `True` / `False`. Shown as Yes/No when converted to a string. |
| `Undefined` | value of a variable that has not been assigned, or a skipped parameter |
| `Null` | missing value from a query / DB field |
| `Type` | `Type("Number")`, compare with `TypeOf(X) = Type("String")` |
| `UUID` | 128-bit unique id (GUID), 32 hex digits with hyphens. No default value. |
| `ValueStorage` | stores any value (picture, file, structure, table) in a DB attribute |

- **Date arithmetic** works in seconds: `CurrentDate() + 60*60` is one hour later.
  `Date2 - Date1` gives seconds (a Number).
- **Implicit conversion with `+`**: the **left** operand decides the result type.
  `"Total: " + 5` gives `"Total: 5"`. `45 + "John"` raises an error (it tries to read "John"
  as a Number). Fix: put the string first, start with `"" + ...`, or use `String(45)`.
- `NOT` works on Booleans: `BadGuy = NOT GoodGuy;`

## 12. Built-in functions

The most common: `StrLen`, `TrimAll`, `StrReplace`, `Int`, `Round`, `CurrentDate`,
`EndOfMonth`, `AddMonth`, `EndOfDay`, `Left`, `String`, `Message`. Check the Syntax Assistant
(Help > Syntax Assistant) for full parameter lists.

**Strings**
| Function | Result |
|---|---|
| `StrLen(S)` | length |
| `TrimAll(S)` / `TrimL(S)` / `TrimR(S)` | strip spaces on both sides / left / right |
| `StrReplace(S, Find, Replace)` | replaces all occurrences |
| `Left(S, N)` / `Right(S, N)` / `Mid(S, Start[, N])` | substring (positions start at 1) |
| `StrFind(S, Sub)` | position, or 0 if not found |
| `Upper(S)` / `Lower(S)` / `Title(S)` | change case |
| `StrSplit(S, ",")` / `StrConcat(Array, ",")` | split to an Array / join an Array |
| `StrStartsWith(S, P)` / `StrEndsWith(S, P)` | Boolean |
| `StrTemplate("%1 of %2", A, B)` | fills placeholders |
| `IsBlankString(S)` | True if the string is empty or only whitespace |
| `Chars.LF`, `Chars.Tab` | special characters |
| `NStr("en = 'Text'; ru = 'Текст'")` | localized string |

**Numbers**: `Int(N)` drops the fraction (4.9+6.7 gives 11). `Round(N[, Digits[, Mode]])` rounds;
negative Digits rounds to tens, hundreds and so on. `Max(a, b, ...)`, `Min(...)`, `Pow(x, y)`,
`Sqrt(x)`, `Log(x)`, `Log10(x)`.

**Dates**: `CurrentDate()` returns the computer's date and time. In server code use
`CurrentSessionDate()`. Other functions: `Year(D)`, `Month(D)`, `Day(D)`, `Hour(D)`, `Minute(D)`,
`Second(D)`, `BegOfDay` / `EndOfDay`, `BegOfMonth` / `EndOfMonth`, `BegOfYear` / `EndOfYear`,
`BegOfWeek`, `BegOfQuarter`, `AddMonth(D, N)` (N can be negative), `WeekDay(D)`.

**Type conversion**
```bsl
S = String(45);                       // "45"
N = Number("12.5");                   // 12.5 (raises an error if the text is not a number)
D = Date(2024, 1, 17);                // or Date(2024,1,17,10,30,0) or Date("20240117")
B = Boolean(1);                       // True
F = Format(1234.5, "NFD=2; NG=");     // "1234.50" (NG= means no digit grouping)
F = Format(CurrentDate(), "DF=dd.MM.yyyy");
F = Format(True, "BF=No; BT=Yes");
Filled = ValueIsFilled(Contractor);   // False for an empty ref, 0, "", empty date, Undefined
```

**Output**: `Message(Text)` is the simple form. In managed forms the modern form is
`Msg = New UserMessage; Msg.Text = "..."; Msg.Field = "Object.Contractor"; Msg.Message();`
(the `Field` line ties the message to a form field).

---

## 13. Universal collections

The three collections differ by **key type**: Array has a Number index starting at 0,
Structure has a String key, and Map can use a key of any type. Create them all with `New`
(`New` works only for types that can be created, so check the Syntax Assistant). `For Each`
works on all of them. `Count()` and `Clear()` work on all of them.

**Array**: an ordered list. Items can be of mixed types.
```bsl
Customers = New Array;            // dynamic; New Array(3) gives 3 Undefined items
Customers.Add("John");
Customers.Add(45);
Message(Customers[0]);            // "John"; Customers.Get(1) gives 45
Customers.Delete(0);              // later items move down: now Customers[0] = 45
Total = Customers.Count();        // last index = Count() - 1 (or UBound())
For Index = 0 To Customers.Count() - 1 Do
	Message(Customers[Index]);
EndDo;
For Each Item In Customers Do
	Message(Item);
EndDo;
```
Methods: `Add(V)`, `Insert(Index, V)`, `Get(I)`, `Set(I, V)`, `Delete(I)`, `Count()`,
`UBound()`, `Find(V)` (index or Undefined), `Clear()`. Reading an index past
the end raises an error.

**Structure**: String keys, accessed by dot or brackets.
```bsl
Customer = New Structure;
Customer.Insert("Name", "John");
Customer.Insert("Age", 45);                 // Insert with an existing key overwrites it
Customer = New Structure("Name, Age", "John", 45);   // short form
Message(Customer.Name + " " + Customer["Age"]);
FoundValue = Undefined;
If Customer.Property("Name", FoundValue) Then   // True if the key exists; 2nd param gets the value
	Message(FoundValue);
EndIf;
For Each KeyValue In Customer Do                // each item is a KeyAndValue
	Message(KeyValue.Key + " = " + KeyValue.Value);
EndDo;
```
Methods: `Insert(Key, Value)`, `Property(Key[, Value])`, `Delete(Key)`, `Count()`,
`Clear()`. Keys are unique and must be valid identifiers. Reading a missing key with a
dot raises an error, so check it with `Property` first.

**Map**: keys of any type (String, Number, Date, references ...). Access with `[ ]` or `Get()`
only, not with a dot.
```bsl
Data = New Map;
Data.Insert("Name", "John");
Data.Insert('19770117', "Birthday");
Data.Insert(45, "Age");
Message(Data["Name"] + " / " + Data.Get(45));   // a missing key returns Undefined, no error
Data[ProductRef] = 10;                          // assigning through [] inserts or overwrites
For Each KeyValue In Data Do
	Message(String(KeyValue.Key) + " = " + String(KeyValue.Value));
EndDo;
```
Methods: `Insert`, `Get`, `Delete`, `Count`, `Clear`. Convert keys and values with
`String()` before you join them into text. Do not rely on the order of Map items (it can come
back in reverse insertion order).

**ValueTable**: an in-memory table (the Syntax Assistant lists it as a universal
collection).
```bsl
Table = New ValueTable;
Table.Columns.Add("Product");
Table.Columns.Add("Quantity", New TypeDescription("Number"));
Row = Table.Add();
Row.Product = ProductRef;
Row.Quantity = 2;
Table.GroupBy("Product", "Quantity");          // group by Product, sum Quantity
Table.Sort("Quantity Desc");
Rows = Table.FindRows(New Structure("Product", ProductRef));
Sum  = Table.Total("Quantity");
Products = Table.UnloadColumn("Product");      // Array
```
A tabular section supports most of the same calls (`Add`, `Count`, `Find`, `FindRows`, `Total`,
`Unload()` to a ValueTable, `Load(Table)`).

**Fixed variants**: `FixedArray`, `FixedStructure` and `FixedMap` are read-only. They are
used to pass data between client and server.

---

## 14. Where code lives: module types

All code lives in **modules**. There are two broad kinds: general-purpose modules (application
module, common modules) and modules that belong to an object.

| Module | Open from | Holds |
|---|---|---|
| Application module (managed) | right-click Configuration > Open application module | `BeforeStart`, `OnStart`, `BeforeExit`, `OnExit`. Runs on the client at startup. |
| Session module | Configuration > Open session module | `SessionParametersSetting`. Server side. |
| Common module **[std detail]** | Common > Common modules | `Export` methods shared by the configuration. Flags: Server, Client, Call from client (Server call), Privileged, Global. |
| Object module | e.g. Document Sales > Other > Object module | object events (`BeforeWrite`, `Posting`, ...) and methods of one data object. Context: `ThisObject`, its attributes by name. |
| Manager module | Document Sales > Other > Manager module | methods for the whole type, called as `Documents.Sales.Method()`. Print commands, presentation. |
| Form module | form > Module tab | form events. Each method needs a directive (`&AtClient`, `&AtServer` ...). |
| Command / record set / value manager modules | | |

**Compilation directives** (form and command modules; also client/server common code):
- `&AtClient`: runs on the client. It cannot touch the database.
- `&AtServer`: a server call that carries the form data. It can read `Object` and the database.
- `&AtServerNoContext`: a server call without form data. It is faster. Pass parameters to it
  and return values from it.
- `&AtClientAtServerNoContext`: compiled for both sides.
- Put the directive on the line above `Procedure`/`Function`, at column 0.

## 15. Object vs Reference vs Manager

Each new metadata object gets several types, for example `DocumentObject.Purchases`,
`DocumentRef.Purchases`, `DocumentManager.Purchases` (and the same for catalogs:
`CatalogObject.X`, `CatalogRef.X`).

| | **Ref** (`DocumentRef.X`, `CatalogRef.X`, `EnumRef.X`) | **Object** (`DocumentObject.X`, `CatalogObject.X`) |
|---|---|---|
| What | pointer to a stored DB record. This is the value saved in attributes. | the full record loaded into memory |
| Use | pass to methods, compare, read fields (read-only) | change attributes, `Write()`, post, copy, delete |
| In the object module | `Ref` (standard attribute) | `ThisObject` is the object. Its attributes can be used by name. |

```bsl
// typical manipulations (server side)
DocObject = Documents.Purchases.CreateDocument();   // new object
DocObject.Date = CurrentSessionDate();
DocObject.Contractor = Catalogs.Contractors.FindByDescription("Pen Inc");
Row = DocObject.ProductList.Add();
Row.Product  = Catalogs.Products.FindByCode("000000001");
Row.Quantity = 1;
DocObject.Write(DocumentWriteMode.Posting);          // write and post

Obj = SomeRef.GetObject();                           // Ref to Object, to edit
Obj.Description = "New name";
Obj.Write();

ItemObj = Catalogs.Products.CreateItem();            // CreateFolder() for groups
EmptyRef = Catalogs.Products.EmptyRef();
Status = Enums.VIPStatuses.VIP;
Value = SomeRef.Description;                         // reading through a Ref works (DB read)
```
- In the object module, standard object methods are available directly, e.g. `PointInTime()`,
  `Write()`, `IsNew()`.
- In Evaluate Expression, a document attribute such as `Contractor` shows the type
  `CatalogRef.Contractors`. Attributes hold references, not objects.

## 16. Events and handlers

An **event handler** is a procedure with a fixed name and signature that the platform calls.
To add one, open the module and pick it from the Procedures and functions list (events with no
handler yet are shown in `<angle brackets>`; for objects, events that already have handlers are
highlighted). The platform then inserts the correct signature. **Before...** events run before the
action and usually have `Cancel`. Set `Cancel = True;` to stop the action. **On...** events run
after the action.

**Application module**
```bsl
Procedure BeforeStart(Cancel)
	// Cancel = True;  stops the application from starting
EndProcedure

Procedure OnStart()
EndProcedure

Procedure BeforeExit(Cancel, WarningText)    // older examples show only (Cancel); 8.3 adds WarningText
	If CurrentDate() < EndOfDay(CurrentDate()) - 6*60*60 Then
		Message("Please keep it open during business hours");
		Cancel = True;
	EndIf;
EndProcedure
```

**Document object module** (signatures as inserted by 8.3)
```bsl
Procedure BeforeWrite(Cancel, WriteMode, PostingMode)   // before saving; fill calculated fields here
	Total = 0;                                          // reset before summing again
	For Each TabSecLine In ProductList Do
		TabSecLine.Amount = TabSecLine.Price * TabSecLine.Quantity;
		Total = Total + TabSecLine.Amount;
	EndDo;
EndProcedure

Procedure Posting(Cancel, PostingMode)        // some examples name the 2nd param Mode
	// register records, e.g. the code made by the Register Records Wizard:
	RegisterRecords.Debt.Write = True;
	Record = RegisterRecords.Debt.Add();
	Record.RecordType = AccumulationRecordType.Expense;
	Record.Period     = Date;
	Record.Contractor = Contractor;
	Record.Total      = Total;
EndProcedure
```
Other common object-module handlers:
| Handler | Signature | Purpose |
|---|---|---|
| `OnWrite` | `(Cancel)` | after writing, inside the same transaction |
| `FillCheckProcessing` | `(Cancel, CheckedAttributes)` | custom checks of required fields. Remove from the array the attributes you check yourself. |
| `UndoPosting` | `(Cancel)` | runs when posting is cleared (register records are cleared automatically) |
| `Filling` | `(FillingData, FillingText, StandardProcessing)` | default values / "create based on" |
| `OnCopy` | `(CopiedObject)` | clear fields when an object is copied |
| `BeforeDelete` | `(Cancel)` | before deletion |
| `OnSetNewNumber` / `OnSetNewCode` | `(StandardProcessing, Prefix)` | number / code prefix |
| Catalog `BeforeWrite` | `(Cancel)` | catalogs have no WriteMode/PostingMode |

- `BeforeWrite` runs on every save, including save without posting. Posting first writes, so
  `BeforeWrite` runs then too. Recalculating in the form's `OnChange`
  event is better for the user, because the result appears before the save.
- Inside handlers use `ThisObject` or plain attribute names (`Total`, `ProductList`).
- To check values in `BeforeWrite`, `Posting` or `FillCheckProcessing`: send a message and
  set `Cancel = True;`.

---

## 17. Debugging

- **F5** (Debug > Start debugging) starts 1C:Enterprise attached to the Designer debugger.
  Starting from the launcher window does not attach the debugger.
- **Breakpoints**: click the left margin or press F9 **[std key]**. Execution stops when it
  reaches the line, and a yellow arrow marks the current line. Do the action in Enterprise
  mode (e.g. Save a document) to trigger the handler.
- **Conditional breakpoint**: right-click > Conditional breakpoint, then type an expression
  (e.g. `TabSecLine.Price = 300`). It shows in blue. Use it so you do not step through every
  loop iteration.
- Disable a breakpoint with right-click > Disable (it turns grey). Debug > Breakpoints list
  shows them all.
- **Stepping**: F11 is Step into (enters the called method). F10 is Step over (runs the method
  in one step). Debug > Continue debugging resumes until the next breakpoint.
- **Inspect values**: hover over a variable. Debug > Immediate window (a watch list).
  **Evaluate Expression** (Shift+F9) shows the value, its type and all properties. Expand
  collections there to see their items. A variable that has not been assigned yet shows as
  undefined.
- **Call stack** (Debug > Call stack): the chain of calls that led here, even across modules.
  Click an entry to jump to it.
- **Performance meter** (Debug > Performance meter): turn it on, step through the code, then
  turn it off. You get the run time of each line.
- An endless loop is a logic error that the syntax check (Ctrl+F7) cannot find. Use the
  debugger.

---

## 18. Common pitfalls (quick checks before handing code back)

1. Number + String raises an error when the number is on the left. Convert it with `String()`
   or put the string first.
2. If a function has a branch with no `Return`, that branch returns `Undefined`.
3. A variable assigned in the main program is not visible in methods. Declare it with `Var`
   at the top.
4. You forgot to reset an accumulator (`Total = 0;`) before the loop in `BeforeWrite`, so totals
   double on every resave.
5. Array indexes start at 0. The last index is `Count() - 1`.
6. A Map is read with `[ ]` or `Get()`, never with a dot. A Structure key read with a dot
   must exist (check it with `Property`).
7. `Val` does not protect a collection's contents. Pass a copy instead.
8. The For Each body uses `Break`, not `Abort`.
9. Attributes hold **Refs**. To change the referenced data, use `.GetObject()`, then `.Write()`.
10. Remove unused methods, commented-out code and TODO notes before you call the code finished.

---
*1c-dev (lite) · © 2026 AliyuYahaya · github.com/AliyuYahaya/1c-dev-lite*
