param(
    [Parameter(Mandatory = $true)][int]$RomacsProcessId,
    [Parameter(Mandatory = $true)][string]$MinibufferMarker
)

$ErrorActionPreference = 'Stop'
Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public static class RomacsEnglishKeyboard
{
    private delegate IntPtr KeyboardHook(int code, IntPtr message, IntPtr data);
    private static KeyboardHook callback;
    private static IntPtr hook;
    private static IntPtr english;
    private static IntPtr pendingWindow;
    private static uint pendingThread;
    private static IntPtr expectedLayout;
    private static IntPtr restoreWindow;
    private static IntPtr previousLayout;
    private static int heldModifiers;
    private static long restoreAfter;
    private static IntPtr imeWindowToRestore;
    private static IntPtr imeLayoutToRestore;
    private static long imeRestoreDeadline;
    private static IntPtr previousConversion;
    private static IntPtr imeConversionToRestore;

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr SetWindowsHookEx(int type, KeyboardHook callback, IntPtr module, uint thread);
    [DllImport("user32.dll")]
    private static extern IntPtr CallNextHookEx(IntPtr hook, int code, IntPtr message, IntPtr data);
    [DllImport("user32.dll")]
    private static extern bool UnhookWindowsHookEx(IntPtr hook);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr GetModuleHandle(string name);
    [DllImport("user32.dll")]
    private static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);
    [DllImport("user32.dll")]
    private static extern IntPtr GetKeyboardLayout(uint thread);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr LoadKeyboardLayout(string id, uint flags);
    [DllImport("user32.dll")]
    private static extern bool PostMessage(IntPtr window, uint message, IntPtr wParam, IntPtr lParam);
    [DllImport("imm32.dll")]
    private static extern IntPtr ImmGetDefaultIMEWnd(IntPtr window);
    [DllImport("user32.dll")]
    private static extern IntPtr SendMessageTimeout(IntPtr window, uint message, IntPtr wParam,
        IntPtr lParam, uint flags, uint timeout, out IntPtr result);

    [DllImport("user32.dll")]
    private static extern short GetAsyncKeyState(int key);
    [DllImport("user32.dll")]
    private static extern int GetKeyboardLayoutList(int count, [Out] IntPtr[] layouts);

    private static void OpenComposerIme(int romacsProcessId, string marker)
    {
        if (!File.Exists(marker))
            return;
        try { File.Delete(marker); }
        catch (IOException) { return; }
        catch (UnauthorizedAccessException) { return; }

        IntPtr window = GetForegroundWindow();
        uint owner;
        uint thread = GetWindowThreadProcessId(window, out owner);
        if (owner != romacsProcessId || GetAsyncKeyState(0x11) < 0 ||
            GetAsyncKeyState(0x12) < 0)
            return;

        IntPtr layout = GetKeyboardLayout(thread);
        if ((layout.ToInt64() & 0xffff) != 0x0404)
        {
            IntPtr[] layouts = new IntPtr[GetKeyboardLayoutList(0, null)];
            GetKeyboardLayoutList(layouts.Length, layouts);
            layout = Array.Find(layouts, item => (item.ToInt64() & 0xffff) == 0x0404);
            if (layout == IntPtr.Zero)
                layout = LoadKeyboardLayout("00000404", 0);
            if (layout == IntPtr.Zero || !RequestLayout(window, thread, layout))
                return;
        }

        restoreWindow = IntPtr.Zero;
        imeWindowToRestore = window;
        imeLayoutToRestore = layout;
        IntPtr conversion;
        imeConversionToRestore = new IntPtr(GetKeyboardLayout(thread) == layout &&
            ReadImeConversion(window, out conversion)
            ? conversion.ToInt64() | 1 : 1);
        imeRestoreDeadline = Stopwatch.GetTimestamp() + Stopwatch.Frequency;
    }

    public static void Run(int romacsProcessId, string minibufferMarker)
    {
        using (var romacs = Process.GetProcessById(romacsProcessId))
        using (var timer = new Timer())
        {
            english = LoadKeyboardLayout("00000409", 0);
            if (english == IntPtr.Zero)
                throw new InvalidOperationException("US English keyboard layout is unavailable.");

            callback = (code, message, data) =>
            {
                if (code >= 0)
                {
                    int key = Marshal.ReadInt32(data);
                    // Left/right Ctrl and Alt. Preserve Right Alt (AltGr).
                    if (key == 0xA2 || key == 0xA3 || key == 0xA4)
                    {
                        int modifier = 1 << (key - 0xA2);
                        long kind = message.ToInt64();
                        if (kind == 0x100 || kind == 0x104)
                        {
                            if (restoreWindow != IntPtr.Zero)
                            {
                                heldModifiers |= modifier;
                            }
                            else
                            {
                                IntPtr window = GetForegroundWindow();
                                uint owner;
                                uint thread = GetWindowThreadProcessId(window, out owner);
                                IntPtr layout = GetKeyboardLayout(thread);
                                if (owner == romacsProcessId && layout != IntPtr.Zero && layout != english)
                                {
                                    IntPtr conversion = new IntPtr(-1);
                                    if ((layout.ToInt64() & 0xffff) == 0x0404)
                                    {
                                        // Always return the Taiwan IME to native input.
                                        IntPtr currentMode;
                                        conversion = new IntPtr(ReadImeConversion(window, out currentMode)
                                            ? currentMode.ToInt64() | 1
                                            : 1);
                                    }
                                    if (RequestLayout(window, thread, english))
                                    {
                                        restoreWindow = window;
                                        previousLayout = layout;
                                        previousConversion = conversion;
                                        heldModifiers = modifier;
                                    }
                                }
                            }
                        }
                        else if (kind == 0x101 || kind == 0x105)
                        {
                            heldModifiers &= ~modifier;
                            if (restoreWindow != IntPtr.Zero && heldModifiers == 0)
                                restoreAfter = Stopwatch.GetTimestamp() + Stopwatch.Frequency / 10;
                        }
                    }
                }
                return CallNextHookEx(hook, code, message, data);
            };
            hook = SetWindowsHookEx(13, callback, GetModuleHandle(null), 0);
            if (hook == IntPtr.Zero)
                throw new Win32Exception(Marshal.GetLastWin32Error());

            string composerMarker = Path.Combine(Path.GetDirectoryName(minibufferMarker), "composer-zhuyin");
            timer.Interval = 25;
            timer.Tick += (sender, args) =>
            {
                if (romacs.HasExited)
                    Application.ExitThread();
                OpenComposerIme(romacsProcessId, composerMarker);
                RestoreImeConversion(romacsProcessId);
                if (pendingWindow != IntPtr.Zero)
                {
                    Console.WriteLine("Romacs layout expected: {0:X}; observed: {1:X}.",
                        expectedLayout.ToInt64(), GetKeyboardLayout(pendingThread).ToInt64());
                    pendingWindow = IntPtr.Zero;
                }
                // Give the editor a brief turn to enter the minibuffer after a shortcut.
                if (restoreWindow != IntPtr.Zero && heldModifiers == 0 &&
                    Stopwatch.GetTimestamp() >= restoreAfter && !File.Exists(minibufferMarker))
                {
                    uint owner;
                    uint thread = GetWindowThreadProcessId(restoreWindow, out owner);
                    if (owner == romacsProcessId && GetKeyboardLayout(thread) == english &&
                        RequestLayout(restoreWindow, thread, previousLayout) &&
                        previousConversion.ToInt64() >= 0)
                    {
                        imeWindowToRestore = restoreWindow;
                        imeLayoutToRestore = previousLayout;
                        imeConversionToRestore = previousConversion;
                        imeRestoreDeadline = Stopwatch.GetTimestamp() + Stopwatch.Frequency;
                    }
                    restoreWindow = IntPtr.Zero;
                }
            };
            try
            {
                uint owner;
                GetWindowThreadProcessId(GetForegroundWindow(), out owner);
                Console.WriteLine("Hook ready for Romacs PID {0}; foreground PID {1}.", romacsProcessId, owner);
                timer.Start();
                Application.Run();
            }
            finally
            {
                UnhookWindowsHookEx(hook);
            }
        }
    }

    private static bool RequestLayout(IntPtr window, uint thread, IntPtr layout)
    {
        if (!PostMessage(window, 0x0050, IntPtr.Zero, layout))
            return false;
        pendingWindow = window;
        pendingThread = thread;
        expectedLayout = layout;
        return true;
    }

    private static bool ReadImeConversion(IntPtr window, out IntPtr conversion)
    {
        IntPtr ime = ImmGetDefaultIMEWnd(window);
        if (ime != IntPtr.Zero && SendMessageTimeout(ime, 0x0283, new IntPtr(1),
            IntPtr.Zero, 2, 25, out conversion) != IntPtr.Zero)
            return true;
        conversion = new IntPtr(-1);
        return false;
    }

    private static void RestoreImeConversion(int romacsProcessId)
    {
        if (imeWindowToRestore == IntPtr.Zero)
            return;
        uint owner;
        uint thread = GetWindowThreadProcessId(imeWindowToRestore, out owner);
        if (owner != romacsProcessId || Stopwatch.GetTimestamp() >= imeRestoreDeadline)
        {
            imeWindowToRestore = IntPtr.Zero;
            Console.WriteLine("IME conversion mode could not be verified.");
            return;
        }
        if (GetForegroundWindow() != imeWindowToRestore || GetKeyboardLayout(thread) != imeLayoutToRestore)
            return;

        IntPtr ime = ImmGetDefaultIMEWnd(imeWindowToRestore);
        IntPtr open;
        IntPtr observed;
        if (ime != IntPtr.Zero &&
            SendMessageTimeout(ime, 0x0283, new IntPtr(5), IntPtr.Zero, 2, 25, out open) != IntPtr.Zero &&
            open != IntPtr.Zero &&
            ReadImeConversion(imeWindowToRestore, out observed) && observed == imeConversionToRestore)
        {
            Console.WriteLine("IME conversion restored: {0:X}.", observed.ToInt64());
            imeWindowToRestore = IntPtr.Zero;
            return;
        }
        IntPtr ignored;
        if (ime != IntPtr.Zero)
        {
            SendMessageTimeout(ime, 0x0283, new IntPtr(6), new IntPtr(1), 2, 25, out ignored);
            SendMessageTimeout(ime, 0x0283, new IntPtr(2), imeConversionToRestore, 2, 25, out ignored);
        }
    }
}
'@
[RomacsEnglishKeyboard]::Run($RomacsProcessId, $MinibufferMarker)
