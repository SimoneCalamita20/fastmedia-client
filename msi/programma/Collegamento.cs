// Crea un collegamento .lnk con l'interfaccia di Windows (IShellLink).
using System;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;
using System.Text;

namespace Fastmedia
{
    internal static class Collegamento
    {
        [ComImport, Guid("00021401-0000-0000-C000-000000000046")] private class ShellLink { }

        [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("000214F9-0000-0000-C000-000000000046")]
        private interface IShellLinkW
        {
            void GetPath([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder f, int n, IntPtr d, int flags);
            void GetIDList(out IntPtr p);
            void SetIDList(IntPtr p);
            void GetDescription([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int n);
            void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string s);
            void GetWorkingDirectory([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int n);
            void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string s);
            void GetArguments([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int n);
            void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string s);
            void GetHotkey(out short k);
            void SetHotkey(short k);
            void GetShowCmd(out int c);
            void SetShowCmd(int c);
            void GetIconLocation([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int n, out int i);
            void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string s, int i);
            void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string s, int r);
            void Resolve(IntPtr h, int f);
            void SetPath([MarshalAs(UnmanagedType.LPWStr)] string s);
        }

        public static void Crea(string file, string programma, string descrizione, string icona, string argomenti = "")
        {
            var l = (IShellLinkW)new ShellLink();
            l.SetPath(programma);
            if (argomenti != "") l.SetArguments(argomenti);   // 3.0.9: «--tray» del vassoio di RustDesk
            l.SetWorkingDirectory(System.IO.Path.GetDirectoryName(programma));
            l.SetDescription(descrizione);
            if (System.IO.File.Exists(icona)) l.SetIconLocation(icona, 0);
            ((IPersistFile)l).Save(file, true);
            Marshal.FinalReleaseComObject(l);
        }

        /// <summary>Il programma che il collegamento apre, "" se non si riesce a leggere.</summary>
        public static string Punta(string file)
        {
            var l = (IShellLinkW)new ShellLink();
            try
            {
                ((IPersistFile)l).Load(file, 0);   // 0 = sola lettura
                var t = new StringBuilder(1024);
                l.GetPath(t, t.Capacity, IntPtr.Zero, 0);
                return t.ToString();
            }
            catch (Exception) { return ""; }
            finally { Marshal.FinalReleaseComObject(l); }
        }
    }
}
