// Cose di Windows usate dall'installazione: registro, processi, servizi, chiamate alla console.
using Microsoft.Win32;
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Management;
using System.Net;
using System.Runtime.InteropServices;
using System.Security.AccessControl;
using System.Security.Cryptography;
using System.Security.Principal;
using System.ServiceProcess;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;

namespace Fastmedia
{
    internal static class Sis
    {
        public static readonly string Windows = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
        public static readonly string Programmi = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
        public static readonly string DatiComuni = Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData);
        public static readonly string Stato = Path.Combine(DatiComuni, "Fastmedia");
        public static readonly string Registro = Path.Combine(Windows, "Temp", "fastmedia-rustdesk.log");
        public static readonly string CartellaSegreta = Path.Combine(Windows, @"System32\config\systemprofile\AppData\Local\Fastmedia");
        public static readonly string[] RoamingServizio = {
            Path.Combine(Windows, @"ServiceProfiles\LocalService\AppData\Roaming"),
            Path.Combine(Windows, @"System32\config\systemprofile\AppData\Roaming") };

        private static bool logControllato;

        public static void Scrivi(string t)
        {
            var r = DateTime.Now.ToString("s") + " [msi] " + t;
            // il registro sta in C:\Windows\Temp, dove scrive anche un utente normale: prima di scriverci come SYSTEM
            // togliamo un eventuale file piantato (collegamento o proprietario non fidato), cosi' non scriviamo altrove.
            try { if (!logControllato) { logControllato = true; ToglieseFileNonFidato(Registro); } } catch (Exception) { }
            try { File.AppendAllText(Registro, r + "\r\n"); } catch (Exception) { }
        }

        private static bool ProprietarioFidato(FileSystemSecurity s)
        {
            try
            {
                var sid = s.GetOwner(typeof(SecurityIdentifier)) as SecurityIdentifier;
                return sid != null && (sid.IsWellKnown(WellKnownSidType.LocalSystemSid)
                    || sid.IsWellKnown(WellKnownSidType.BuiltinAdministratorsSid)
                    || sid.Value == "S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464");  // TrustedInstaller
            }
            catch (Exception) { return false; }
        }

        private static void ToglieseFileNonFidato(string f)
        {
            var fi = new FileInfo(f);
            if (!fi.Exists) return;
            if ((fi.Attributes & FileAttributes.ReparsePoint) != 0 || !ProprietarioFidato(fi.GetAccessControl())) File.Delete(f);
        }

        private static DirectorySecurity PermessiSoloAdmin()
        {
            var ds = new DirectorySecurity();
            ds.SetAccessRuleProtection(true, false);  // niente ereditarieta': valgono solo le regole qui sotto
            foreach (var t in new[] { WellKnownSidType.LocalSystemSid, WellKnownSidType.BuiltinAdministratorsSid })
                ds.AddAccessRule(new FileSystemAccessRule(new SecurityIdentifier(t, null), FileSystemRights.FullControl,
                    InheritanceFlags.ContainerInherit | InheritanceFlags.ObjectInherit, PropagationFlags.None, AccessControlType.Allow));
            return ds;
        }

        /// <summary>Cartella usata da SYSTEM: permessi solo a SYSTEM e Administrators. In ProgramData un utente normale puo' creare
        /// cartelle e file prima di noi, e chi ne e' proprietario puo' rimettersi i permessi: quello che non e' di SYSTEM o degli
        /// amministratori si mette da parte con un altro nome, quindi i segni che leggiamo li abbiamo scritti noi.</summary>
        public static void BlindaCartella(string dir)
        {
            for (var giro = 0; giro < 3; giro++)
            {
                var di = new DirectoryInfo(dir);
                if (di.Exists && (di.Attributes & FileAttributes.ReparsePoint) != 0) { Directory.Delete(dir); di = new DirectoryInfo(dir); }
                if (di.Exists && !ProprietarioFidato(di.GetAccessControl(AccessControlSections.Owner)))
                {
                    var parte = dir + ".non-fidata-" + Guid.NewGuid().ToString("N");
                    Directory.Move(dir, parte);   // se non ci riesce e' un errore: ci si ferma prima di installare
                    Scrivi("Cartella " + dir + " creata da un utente: messa da parte in " + parte);
                }
#if PROVE
                if (PrimaDiCreare != null) { var f = PrimaDiCreare; PrimaDiCreare = null; f(); }   // prove: la cartella compare proprio adesso
#endif
                // se intanto la cartella e' comparsa, CreateDirectory non dice niente e non mette i permessi: si riguarda di chi e'
                Directory.CreateDirectory(dir, PermessiSoloAdmin());
                di = new DirectoryInfo(dir);
                if (!di.Exists || (di.Attributes & FileAttributes.ReparsePoint) != 0 || !ProprietarioFidato(di.GetAccessControl(AccessControlSections.Owner))) continue;
                di.SetAccessControl(PermessiSoloAdmin());  // c'era gia': SYSTEM puo' sempre riscrivere i permessi
                foreach (var f in di.GetFiles())
                    if ((f.Attributes & FileAttributes.ReparsePoint) != 0 || !ProprietarioFidato(f.GetAccessControl(AccessControlSections.Owner)))
                    { Scrivi("Tolgo " + f.FullName + ": non l'ha scritto un amministratore"); f.Delete(); }
                return;
            }
            throw new Fermo("La cartella " + dir + " viene ricreata di continuo da un altro utente: non installo niente, avvisa Fastmedia.");
        }

        public static readonly string Temp = Path.Combine(Stato, "temp");

        /// <summary>Cartella temporanea chiusa agli utenti normali per tutti i programmi che lanciamo (la ereditano): RustDesk ci scrive
        /// file con un nome fisso e poi li esegue. I Windows aggiornati hanno gia' C:\Windows\SystemTemp, gli altri no. Il
        /// servizio di RustDesk lo avvia Windows, non noi: per quello non cambia niente.</summary>
        public static void TempProtetta()
        {
            BlindaCartella(Temp);
            foreach (var d in Directory.GetDirectories(Temp)) TogliCartella(d);   // resti della volta prima
            foreach (var f in Directory.GetFiles(Temp)) Togli(f);
            Environment.SetEnvironmentVariable("TEMP", Temp);
            Environment.SetEnvironmentVariable("TMP", Temp);
        }

        /// <summary>Copia un file nella cartella chiusa, ma lo lascia leggere agli utenti (l'icona dei collegamenti).</summary>
        public static void CopiaLeggibile(string da, string a)
        {
            File.Copy(da, a, true);
            var fs = new FileSecurity();
            fs.SetAccessRuleProtection(true, false);
            foreach (var t in new[] { WellKnownSidType.LocalSystemSid, WellKnownSidType.BuiltinAdministratorsSid })
                fs.AddAccessRule(new FileSystemAccessRule(new SecurityIdentifier(t, null), FileSystemRights.FullControl, AccessControlType.Allow));
            fs.AddAccessRule(new FileSystemAccessRule(new SecurityIdentifier(WellKnownSidType.BuiltinUsersSid, null), FileSystemRights.ReadAndExecute, AccessControlType.Allow));
            new FileInfo(a).SetAccessControl(fs);
        }

#if PROVE
        public static Action PrimaDiCreare;
#endif

        public static void Pausa(double secondi) { Thread.Sleep((int)(secondi * 1000)); }

        /// <summary>Le cartelle AppData\Roaming di tutti gli utenti del PC.</summary>
        /// <summary>MSI 3.0.4 (voce msi-unico-lettura-profili), 3.0.5 (Decisione 86): la configurazione di <paramref name="nome"/> nei
        /// profili degli utenti, col testo e se e' «certa»: il file aperto e' dell'utente di quel profilo (o degli amministratori, se
        /// quell'utente e' un amministratore del PC). Un file di un altro proprietario esce come non certo; uno che non si legge o
        /// oltre 1 MB esce col testo null. Come Fm-LeggiProfili del comando (lavoro 72): nel dubbio chi chiama si ferma.</summary>
        public static List<Tuple<string, bool>> LeggiProfili(string nome)
        {
            var testi = new List<Tuple<string, bool>>();
            HashSet<string> amm = null;
            RegistryKey lista;
            try { lista = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList"); } catch (Exception) { return testi; }
            if (lista == null) return testi;
            using (lista)
                foreach (var sid in lista.GetSubKeyNames())
                {
                    if (!Regex.IsMatch(sid, "^S-1-(5-21|12-1)-")) continue;
                    string f;
                    try
                    {
                        string profilo;
                        using (var k = lista.OpenSubKey(sid)) profilo = k == null ? "" : (k.GetValue("ProfileImagePath") as string ?? "");
                        if (profilo == "") continue;
                        f = Path.Combine(Environment.ExpandEnvironmentVariables(profilo), "AppData", "Roaming", nome, "config", nome + "2.toml");
                        if (!File.Exists(f)) continue;
                    }
                    catch (Exception) { continue; }   // profilo su un disco che non c'e': niente file, come il comando
                    try
                    {
                        using (var fs = new FileStream(f, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
                        {
                            var di = (fs.GetAccessControl().GetOwner(typeof(SecurityIdentifier)) as SecurityIdentifier);
                            var dello = di == null ? "" : di.Value;
                            var certo = dello == sid;
                            if (!certo && dello == "S-1-5-32-544")
                            {
                                if (amm == null) amm = Amministratori();
                                certo = sid.EndsWith("-500") || amm.Contains(sid);
                            }
                            if (fs.Length > 1024 * 1024) throw new IOException("file troppo grande");
                            using (var r = new StreamReader(fs)) testi.Add(Tuple.Create(r.ReadToEnd(), certo));
                        }
                    }
                    catch (Exception) { testi.Add(Tuple.Create((string)null, false)); }
                }
            return testi;
        }

        /// <summary>SID dei membri del gruppo locale Administrators (S-1-5-32-544, qualunque sia la lingua di Windows).</summary>
        private static HashSet<string> Amministratori()
        {
            var s = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            try
            {
                using (var q = new ManagementObjectSearcher("SELECT * FROM Win32_Group WHERE LocalAccount=TRUE AND SID='S-1-5-32-544'"))
                    foreach (ManagementObject g in q.Get())
                        foreach (ManagementBaseObject m in g.GetRelated("Win32_Account", "Win32_GroupUser", null, null, "PartComponent", "GroupComponent", false, null))
                        { var x = m["SID"] as string; if (!string.IsNullOrEmpty(x)) s.Add(x); }
            }
            catch (Exception) { }
            return s;
        }

        /// <summary>MSI 3.0.4 (voce msi-unico-rustdesk-msi): il codice di prodotto del RustDesk installato col suo MSI, se c'e'.</summary>
        public static List<string> MsiRustDesk()
        {
            var g = new List<string>();
            try
            {
                using (var u = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall"))
                    if (u != null)
                        foreach (var n in u.GetSubKeyNames())
                        {
                            if (!Regex.IsMatch(n, "^\\{[0-9A-Fa-f-]{36}\\}$")) continue;
                            using (var k = u.OpenSubKey(n))
                                if (k != null && Convert.ToString(k.GetValue("WindowsInstaller")) == "1" && (k.GetValue("DisplayName") as string) == "RustDesk") g.Add(n);
                        }
            }
            catch (Exception) { }
            return g;
        }

        public static string Sha256(string file)
        {
            using (var h = SHA256.Create())
            using (var f = File.OpenRead(file)) return BitConverter.ToString(h.ComputeHash(f)).Replace("-", "");
        }

        /// <summary>Versione del programma («1.5.3»), null se non si legge.</summary>
        public static Version VersioneFile(string exe)
        {
            try
            {
                var m = Regex.Match(FileVersionInfo.GetVersionInfo(exe).ProductVersion ?? "", "^[0-9.]+");
                Version v; return Version.TryParse(m.Value, out v) ? v : null;
            }
            catch (Exception) { return null; }
        }

        // ---------------------------------------------------------------- processi
        /// <summary>3.0.7 (lavoro 81): cartella di lavoro di tutto quello che lanciamo. Mai quella dei file dell'MSI: il «--tray» che
        /// parte dall'installazione la eredita e la tiene in uso, cosi' Windows Installer non la puo' togliere aggiornando.</summary>
        public static readonly string CartellaDiLavoro = Path.Combine(Windows, "System32");

        public static Process Avvia(string exe, string argomenti)
        {
            return Process.Start(new ProcessStartInfo(exe, argomenti) { UseShellExecute = false, CreateNoWindow = true, WorkingDirectory = CartellaDiLavoro });
        }

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool MoveFileEx(string da, string a, int modo);

        /// <summary>Fa togliere a Windows al prossimo riavvio il file o la cartella (una cartella solo se allora e' vuota):
        /// finisce in PendingFileRenameOperations. False se non si e' potuto.</summary>
        public static bool TogliAlRiavvio(string percorso)
        {
            const int MOVEFILE_DELAY_UNTIL_REBOOT = 4;
            return MoveFileEx(percorso, null, MOVEFILE_DELAY_UNTIL_REBOOT);
        }

        /// <summary>Lancia il programma e restituisce quello che scrive (al massimo un minuto).</summary>
        public static string Leggi(string exe, string argomenti)
        {
            try
            {
                using (var p = new Process())
                {
                    var o = new StringBuilder();
                    p.StartInfo = new ProcessStartInfo(exe, argomenti) { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true };
                    p.OutputDataReceived += (s, e) => { if (e.Data != null) lock (o) o.AppendLine(e.Data); };
                    p.Start(); p.BeginOutputReadLine();
                    if (!p.WaitForExit(60000)) { try { p.Kill(); } catch (Exception) { } }
                    Pausa(0.3);   // le ultime righe arrivano un attimo dopo l'uscita (WaitForExit() aspetterebbe anche i figli)
                    lock (o) return o.ToString().Trim();
                }
            }
            catch (Exception e) { Scrivi(Path.GetFileName(exe) + " non risponde: " + e.Message); return ""; }
        }

        public static string LeggiId(string exe, int tentativi = 1)
        {
            for (var i = 0; i < tentativi; i++)
            {
                if (i > 0) Pausa(2);
                var id = Regex.Replace(Leggi(exe, "--get-id"), "[^0-9]", "");
                if (id != "") return id;
            }
            return "";
        }

        public static void Chiudi(string processo)
        {
            foreach (var p in Process.GetProcessesByName(processo)) try { p.Kill(); } catch (Exception) { }
        }

        private static bool InCorso(string inizio, string argomento)
        {
            try
            {
                using (var q = new ManagementObjectSearcher("SELECT CommandLine FROM Win32_Process WHERE Name LIKE '" + inizio + "%'"))
                    return q.Get().Cast<ManagementBaseObject>().Any(p => ((p["CommandLine"] as string) ?? "").Contains(argomento));
            }
            catch (Exception) { return false; }
        }

        /// <summary>Installa un programma di assistenza e aspetta che abbia finito davvero (al massimo 3 minuti): il file
        /// apre un secondo processo con gli stessi argomenti ed esce subito.</summary>
        public static void InstallaSilenzioso(string setup, string exe, string servizio)
        {
            using (var p = Avvia(setup, "--silent-install"))
                for (var i = 0; i < 90; i++)
                {
                    Pausa(2);
                    if (!p.HasExited || InCorso(Path.GetFileNameWithoutExtension(exe), "--silent-install")) continue;
                    if (File.Exists(exe) && (Servizio(servizio) != null || i >= 10)) break;
                }
        }

        public static void Disinstalla(string exe)
        {
            try { using (var p = Avvia(exe, "--uninstall")) p.WaitForExit(120000); } catch (Exception e) { Scrivi("disinstallazione non avviata: " + e.Message); }
        }

        // ---------------------------------------------------------------- servizi
        public static ServiceController Servizio(string nome)
        {
            return ServiceController.GetServices().FirstOrDefault(s => s.ServiceName.Equals(nome, StringComparison.OrdinalIgnoreCase));
        }

        public static void FermaServizio(string nome)
        {
            try { var s = Servizio(nome); if (s != null && s.Status != ServiceControllerStatus.Stopped) { s.Stop(); s.WaitForStatus(ServiceControllerStatus.Stopped, TimeSpan.FromSeconds(30)); } } catch (Exception) { }
        }

        public static void AvviaServizio(string nome)
        {
            try { var s = Servizio(nome); if (s != null && s.Status != ServiceControllerStatus.Running) { s.Start(); s.WaitForStatus(ServiceControllerStatus.Running, TimeSpan.FromSeconds(30)); } } catch (Exception) { }
        }

        public static void RiavviaServizio(string nome) { FermaServizio(nome); AvviaServizio(nome); }

        public static void AspettaServizio(string nome)
        {
            for (var i = 0; i < 30; i++) { var s = Servizio(nome); if (s != null && s.Status == ServiceControllerStatus.Running) return; Pausa(2); }
        }

        public static string Sc(string argomenti) { return Leggi(Path.Combine(Windows, @"System32\sc.exe"), argomenti); }

        public static void AvvioServizio(string nome, bool acceso)
        {
            if (Servizio(nome) != null) Sc("config " + nome + " start= " + (acceso ? "auto" : "disabled"));
        }

        // ---------------------------------------------------------------- console
        /// <summary>Indirizzo della console: fisso. Un altro indirizzo si accetta solo se e' questo stesso PC (prove).</summary>
        public static string Console = "https://support.fastmedia.it";

        public static Dictionary<string, object> Chiama(string percorso, object dati, int secondi)
        {
            ServicePointManager.SecurityProtocol |= (SecurityProtocolType)3072;   // TLS 1.2 anche con .NET 4.5
            var corpo = Encoding.UTF8.GetBytes(new JavaScriptSerializer().Serialize(dati));
            var r = (HttpWebRequest)WebRequest.Create(Console + percorso);
            r.Method = "POST"; r.ContentType = "application/json; charset=utf-8"; r.Timeout = secondi * 1000; r.ReadWriteTimeout = secondi * 1000;
            r.UserAgent = "FastmediaInstalla"; r.AllowAutoRedirect = false; r.ContentLength = corpo.Length;
            using (var s = r.GetRequestStream()) s.Write(corpo, 0, corpo.Length);
            using (var risposta = (HttpWebResponse)r.GetResponse())
            {
                if (risposta.StatusCode != HttpStatusCode.OK) throw new WebException("risposta " + (int)risposta.StatusCode);
                using (var l = new StreamReader(risposta.GetResponseStream(), Encoding.UTF8))
                    return new JavaScriptSerializer { MaxJsonLength = 4 << 20 }.Deserialize<Dictionary<string, object>>(l.ReadToEnd()) ?? new Dictionary<string, object>();
            }
        }

        public static string TestoErrore(Exception e)
        {
            var w = e as WebException;
            try
            {
                if (w != null && w.Response != null)
                    using (var l = new StreamReader(w.Response.GetResponseStream(), Encoding.UTF8))
                    { var t = l.ReadToEnd(); return e.Message + " " + t.Substring(0, Math.Min(300, t.Length)).Replace("\r", " ").Replace("\n", " "); }
            }
            catch (Exception) { }
            return e.Message;
        }

        public static string Voce(Dictionary<string, object> d, string nome)
        {
            object v; return d != null && d.TryGetValue(nome, out v) && v != null ? Convert.ToString(v) : "";
        }

        public static string[] Elenco(Dictionary<string, object> d, string nome)
        {
            object v; var a = d != null && d.TryGetValue(nome, out v) ? v as System.Collections.IEnumerable : null;
            return a == null || a is string ? new string[0] : a.Cast<object>().Select(x => Convert.ToString(x)).ToArray();
        }

        // ---------------------------------------------------------------- file
        public static string LeggiFile(string f) { try { return File.Exists(f) ? File.ReadAllText(f).Trim() : ""; } catch (Exception) { return ""; } }
        public static void Togli(string f) { try { if (File.Exists(f)) File.Delete(f); } catch (Exception) { } }
        public static void TogliCartella(string d) { try { if (Directory.Exists(d)) Directory.Delete(d, true); } catch (Exception) { } }
        public static bool Collegamento(string p) { return (File.GetAttributes(p) & FileAttributes.ReparsePoint) != 0; }
    }
}
