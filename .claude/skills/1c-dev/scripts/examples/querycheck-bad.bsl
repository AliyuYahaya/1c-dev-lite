Function Summary()
	OldPrivilegedMode = PrivilegedMode();
	SetPrivilegedMode(True);
	Query = New Query(
	"SELECT
	|	Classes.Class AS Class,
	|	ISNULL(Classes.Class.Grade.Description, """") AS GradeName,
	|	PRESENTATION(Classes.Class.Grade) AS GradeTitle
	|FROM
	|	TT_Classes AS Classes
	|ORDER BY
	|	GradeTitle,
	|	Class
	|;
	|SELECT
	|	Pairs.Class AS Class,
	|	1 AS Sheets
	|INTO TT_Sheets
	|FROM
	|	TT_Pairs AS Pairs
	|;
	|SELECT
	|	Sheets.Class AS Class,
	|	Sheets.Sheets AS Sheets
	|FROM
	|	TT_Pairs AS Pairs
	|		LEFT JOIN TT_Sheets AS Sheets
	|;
	|SELECT
	|	Recipients.Ref AS Ref
	|FROM
	|	Document.BulkMail AS BulkMail
	|		LEFT JOIN Document.BulkMail.Recipients AS Recipients
	|		ON BulkMail.Ref = Recipients.Ref
	|		ON Pairs.Class = Sheets.Class");
	Users = New Map;
	LeaveArea(OldPrivilegedMode);
	Return Query;
EndFunction

Procedure LeaveArea(OldPrivilegedMode)
	CommonUse.SetSessionSeparation(False);
	SetPrivilegedMode(OldPrivilegedMode);
EndProcedure
