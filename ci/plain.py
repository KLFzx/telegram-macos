"""plain.py <command> ...: runs a command on Windows without the privileges to back up and restore files.

Git Bash turns them on for an administrator and its programs inherit them. With them a folder that denies its listing is listed all the
same, so tests of such folders fail although they pass from an ordinary terminal.
"""
import ctypes
import subprocess
import sys
from ctypes import wintypes


class Privilege(ctypes.Structure):
    _fields_ = [("count", wintypes.DWORD), ("low", wintypes.DWORD), ("high", wintypes.LONG), ("attributes", wintypes.DWORD)]


kernel, security = ctypes.WinDLL("kernel32", use_last_error=True), ctypes.WinDLL("advapi32", use_last_error=True)
kernel.GetCurrentProcess.restype = wintypes.HANDLE
security.OpenProcessToken.argtypes = [wintypes.HANDLE, wintypes.DWORD, ctypes.POINTER(wintypes.HANDLE)]
security.LookupPrivilegeValueW.argtypes = [wintypes.LPCWSTR, wintypes.LPCWSTR, ctypes.c_void_p]
security.AdjustTokenPrivileges.argtypes = [wintypes.HANDLE, wintypes.BOOL, ctypes.POINTER(Privilege), wintypes.DWORD, ctypes.POINTER(Privilege), ctypes.POINTER(wintypes.DWORD)]
token = wintypes.HANDLE()
if not security.OpenProcessToken(kernel.GetCurrentProcess(), 0x28, ctypes.byref(token)):
    raise ctypes.WinError(ctypes.get_last_error())
for name in ("SeBackupPrivilege", "SeRestorePrivilege"):
    wanted, before, size = Privilege(count=1), Privilege(), wintypes.DWORD()
    if not security.LookupPrivilegeValueW(None, name, ctypes.byref(wanted, Privilege.low.offset)):
        raise ctypes.WinError(ctypes.get_last_error())
    if not security.AdjustTokenPrivileges(token, False, ctypes.byref(wanted), ctypes.sizeof(before), ctypes.byref(before), ctypes.byref(size)):
        raise ctypes.WinError(ctypes.get_last_error())
    print(f"{name} was {'on' if before.count and before.attributes & 2 else 'off'}", flush=True)
sys.exit(subprocess.run(sys.argv[1:]).returncode)
