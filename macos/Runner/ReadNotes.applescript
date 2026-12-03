-- Reads every Apple note for TaskEra. Changes nothing.
-- Returns one {ids, names, texts, dates, locked} per folder.
set out to {}
set skippedFolders to {"Recently Deleted", "Zuletzt gelöscht", "Suppressions récentes", "Supprimés récemment", "Eliminado", "Eliminados", "Apagadas", "Apagados", "Eliminati di recente", "Recent verwijderd", "最近削除した項目", "최근 삭제된 항목", "最近删除", "المحذوفة مؤخرًا"}
with timeout of 3600 seconds
	tell application "Notes"
		repeat with f in (get folders)
			if name of f is not in skippedFolders then
				try
					tell (notes of f) to set {i, n, t, c, p} to {id, name, plaintext, creation date, password protected}
				on error
					-- One unreadable note must not hide the rest.
					set {i, n, t, c, p} to {{}, {}, {}, {}, {}}
					repeat with x in (get notes of f)
						try
							set {i1, n1, t1, c1, p1} to {id of x, name of x, plaintext of x, creation date of x, password protected of x}
							set end of i to i1
							set end of n to n1
							set end of t to t1
							set end of c to c1
							set end of p to p1
						end try
					end repeat
				end try
				set end of out to {i, n, t, c, p}
			end if
		end repeat
	end tell
end timeout
return out
