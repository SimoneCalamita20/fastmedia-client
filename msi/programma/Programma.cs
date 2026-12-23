// FastmediaInstalla.exe - lo lancia il pacchetto MSI di Fastmedia Assistenza Remota, come SYSTEM.
// Installa (o aggiorna) il programma di assistenza che sta accanto, lo collega alla sede scritta nel nome del file .msi e,
// se c'e' il codice, attiva l'accesso diretto dei tecnici. Non scarica e non esegue codice dalla rete, con una sola eccezione:
// lo script del «controllo giornaliero», per i soli clienti che lo hanno acceso (vedi ControlloGiornaliero).
// Registro di tutto quello che fa: C:\Windows\Temp\fastmedia-rustdesk.log
// Le regole sono quelle del comando dell'accesso diretto della console (Decisioni 52, 55, 56, 58, lavoro 59).
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Security.AccessControl;
using System.Security.Cryptography;
using System.Security.Principal;
using System.Text;
using System.Text.RegularExpressions;
using Microsoft.Win32;

namespace Fastmedia
{
    /// <summary>Ci si ferma con un motivo scritto nel registro; il PC resta com'era.</summary>
    internal sealed class Fermo : Exception { public Fermo(string motivo) : base(motivo) { } }

    internal static class Programma
    {
        private const string RD = "RustDesk", FM = "FastmediaAssistenza";
        private static readonly string RdExe = Path.Combine(Sis.Programmi, @"RustDesk\rustdesk.exe");
        private static readonly string FmExe = Path.Combine(Sis.Programmi, @"FastmediaAssistenza\FastmediaAssistenza.exe");
        private static readonly string SegnoRd = Path.Combine(Sis.Stato, "rustdesk-da-msi.txt");
        private static readonly string SegnoFm = Path.Combine(Sis.Stato, "fastmediaassistenza-da-msi.txt");
        private static readonly string SegnoRelease = Path.Combine(Sis.Stato, "programma-release.txt");
        private static readonly string SegnoConfig = Path.Combine(Sis.Stato, "configurazione-sede.txt");
        private static readonly string FileSegreto = Path.Combine(Sis.CartellaSegreta, "pc-segreto.txt");
        // 3.0.9 (lavoro 90, Decisione 99): RustDesk lasciato fermo al passaggio a FastmediaAssistenza. Il segno (data UTC e ID, scritto
        // una volta sola) lo legge il controllo giornaliero: dal giorno dopo toglie RustDesk se FastmediaAssistenza funziona
        private static readonly string SegnoFermo = Path.Combine(Sis.Stato, "rustdesk-fermo.txt");
        // RustDesk 1.5.5 si avvia con Windows solo con questo collegamento (provato su Windows, lavoro 90)
        private static readonly string Vassoio = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonStartup), "RustDesk Tray.lnk");
        // 3.0.10 (lavoro 92, Decisione 101): segno che lascia il controllo giornaliero quando ripiega su RustDesk (giro-v3)
        private static readonly string SegnoRipiego = Path.Combine(Sis.Stato, "ripiego-rustdesk.txt");
        private const string AttivitaGiro = "Fastmedia Assistenza - controllo giornaliero";
        private const string ChiaveRegistro = @"SOFTWARE\Fastmedia\Assistenza";

        private static Dictionary<string, string> arg;
        private static bool tecnici;
        private static string Arg(string n) { string v; return arg.TryGetValue(n, out v) ? v : ""; }

        // La riga di comando la scrive l'MSI (costruisci.py). GENERICO arriva da una proprieta' PRIVATA messa dall'MSI
        // (type 51) solo se vale esattamente "1", quindi non e' piu' un valore di chi installa; FMSEDE e OriginalDatabase
        // restano interpolati ma FMSEDE lo puo' mettere solo un amministratore (non e' in SecureCustomProperties) e un
        // percorso non puo' contenere virgolette. In piu' la trattiamo tutta come non fidata: la riga grezza deve avere la
        // forma «verbo (--chiave valore)...» con i valori o fra virgolette senza virgolette dentro o senza spazi (cosi' una
        // virgoletta "sfondata" rompe la forma ed e' rifiutata); ogni verbo accetta solo le sue chiavi; chiave sconosciuta,
        // ripetuta o senza valore, o valore fuori formato: tutto si ferma senza toccare il PC.
        private static readonly Dictionary<string, string[]> AMMESSI = new Dictionary<string, string[]>
        {
            { "installa", new[] { "programma", "impronta", "versione", "release", "variante", "generico", "sede", "msi"
#if PROVE
                , "console"
#endif
            } },
            { "disinstalla", new[] { "variante" } },
#if PROVE
            { "leggi-nome", new[] { "msi", "scrivi" } },
            { "prova", new[] { "programma", "impronta", "versione", "release", "variante", "generico", "console", "sede", "msi", "prova" } },
#endif
        };

        private static readonly Dictionary<string, Regex> FORMATO = new Dictionary<string, Regex>
        {
            { "programma", new Regex(@"^[A-Za-z0-9._-]{1,64}\z") },   // solo un nome di file, mai un percorso
            { "impronta", new Regex(@"^[0-9a-fA-F]{64}\z") },
            { "versione", new Regex(@"^[0-9]{1,5}(\.[0-9]{1,5}){0,3}\z") },
            { "release", new Regex(@"^[A-Za-z0-9._-]{0,40}\z") },
            { "variante", new Regex(@"^(tecnici)?\z") },
            { "generico", new Regex(@"^1?\z") },                      // solo "1" o niente (lo mette l'MSI, non chi installa)
            { "sede", Sede.FORMATO },                                 // token o nome del file: stesse regole di Sede
            { "msi", new Regex(@"^[^""]{0,400}\z", RegexOptions.Singleline) },  // un percorso non ha virgolette
#if PROVE
            { "console", new Regex(@"^(http://127\.0\.0\.1:[0-9]{1,5})?\z") },
            { "prova", new Regex(@"^[a-z-]{1,20}\z") },
            { "scrivi", new Regex(@"^[^""]{1,400}\z", RegexOptions.Singleline) },
#endif
        };

        // la riga grezza deve essere: exe (fra virgolette o senza spazi) + (chiave/valore)... con valori senza virgolette dentro
        private static readonly Regex RIGA_GREZZA = new Regex(
            "^\\s*(?:\"[^\"]*\"|[^\\s\"]+)(?:\\s+(?:--[a-z][a-z-]*|\"[^\"]*\"|[^\\s\"]+))*\\s*\\z");

        /// <summary>Nome del file senza la sede e il codice: nel registro non devono finire.</summary>
        private static string SenzaSede(string nome) { return Regex.Replace(nome ?? "", "(?i)(-licensed-).*(?=\\.msi)", "$1..."); }
        private static string Breve(string t) { return Regex.Replace(t ?? "", "[^ -~]", "?").Substring(0, Math.Min(40, (t ?? "").Length)); }

        private static Dictionary<string, string> LeggiArgomenti(string verbo, string[] a)
        {
            var d = new Dictionary<string, string>();
            string[] ammessi;
            if (!AMMESSI.TryGetValue(verbo, out ammessi)) return d;   // verbo sconosciuto: Main restituisce 2
            if (!RIGA_GREZZA.IsMatch(Environment.CommandLine ?? "")) throw new Fermo("Riga di comando malformata (virgolette fuori posto).");
            var set = new HashSet<string>(ammessi);
            for (var i = 1; i < a.Length; i += 2)
            {
                var chiave = a[i] ?? "";
                if (!chiave.StartsWith("--") || chiave.Length <= 2) throw new Fermo("Argomento inatteso sulla riga di comando: " + Breve(chiave));
                chiave = chiave.Substring(2);
                if (!set.Contains(chiave)) throw new Fermo("Argomento non riconosciuto: --" + Breve(chiave));
                if (d.ContainsKey(chiave)) throw new Fermo("Argomento ripetuto: --" + chiave);
                if (i + 1 >= a.Length) throw new Fermo("Argomento senza valore: --" + chiave);
                var valore = a[i + 1] ?? "";
                Regex f;
                if (FORMATO.TryGetValue(chiave, out f) && !f.IsMatch(valore)) throw new Fermo("Valore non valido per --" + chiave + (chiave == "sede" || chiave == "msi" ? "" : ": " + Breve(valore)));
                d[chiave] = valore;
            }
            return d;
        }

        // programma in uso (RustDesk ufficiale o FastmediaAssistenza) e stato del passaggio dall'uno all'altro
        private static string app = RD, exe = RdExe, idVecchio = "";
        private static string esitoCodice = "";   // 3.0.8 (lavoro 84): codice del server, per dire alla console che ci si e' fermati
        private static bool togliUfficiale, migra;
        private static bool fmRiattivato;   // 3.0.10: FastmediaAssistenza era fermo e disattivato dal controllo giornaliero e l'ho riacceso
        private static readonly List<string> creati = new List<string>();

        private static int Main(string[] a)
        {
            var verbo = a.Length > 0 ? a[0] : "";
            // 3.0.7 (lavoro 81): l'MSI ci lancia con la sua cartella come cartella di lavoro e i programmi che lanciamo la
            // erediterebbero (il «--tray» la tiene in uso per sempre): si lavora da System32
            try { Environment.CurrentDirectory = Sis.CartellaDiLavoro; } catch (Exception) { }
            try
            {
                arg = LeggiArgomenti(verbo, a);
            }
            catch (Fermo e) { Sis.Scrivi("FERMO: " + e.Message); return 1603; }
            tecnici = Arg("variante") == "tecnici";
#if PROVE
            // Console finta su questo stesso PC: SOLO nella build di prova, mai in quella distribuita (il controllo in
            // costruzione fallisce se questa scritta finisce nell'MSI da pubblicare). In produzione la console e' fissa.
            const string ConsoleDiProva = "FASTMEDIA_PROVE_CONSOLE_LOCALE_7Q";
            if (Regex.IsMatch(Arg("console"), "^http://127\\.0\\.0\\.1:[0-9]{1,5}\\z")) { Sis.Console = Arg("console"); Sis.Scrivi(ConsoleDiProva + ": " + Sis.Console); }
#endif
            try
            {
                switch (verbo)
                {
                    case "installa": Installa(); TogliCartellaVecchia(); return 0;
                    case "disinstalla": Disinstalla(); return 0;
#if PROVE
                    case "leggi-nome":   // per le prove: legge il nome e scrive quello che ha capito, senza toccare il PC
                        var s = Sede.DalNome(Arg("msi"));
                        File.WriteAllText(Arg("scrivi"), s == null ? "non valido" : string.Join("|", s.Host, s.Api, s.Chiave, s.Codice, s.Interna, s.Config()));
                        return s == null ? 1 : 0;
                    case "prova":        // per le prove: controlla gli argomenti o la scelta della sede, senza toccare il PC
                        if (Arg("prova") == "sede") { var sd = ScegliSede(); Sis.Scrivi("prova sede: " + (sd == null ? "(nessuna)" : sd.Testo)); }
                        if (Arg("prova") == "cartelle") ProvaCartelle();
                        return 0;
#endif
                    default: return 2;
                }
            }
            catch (Fermo e) { Sis.Scrivi("FERMO: " + e.Message); DiConsole(e.Message); return 1603; }
            catch (Exception e)
            {
                Sis.Scrivi("ERRORE: " + e);
                DiConsole("errore imprevisto: " + e.Message);
                // un errore a meta' del passaggio non deve lasciare il PC senza programma: RustDesk torna com'era
                try { if (togliUfficiale) RimettiUfficiale(); } catch (Exception e2) { Sis.Scrivi("ERRORE: " + e2.Message); }
                return 1603;
            }
        }

        /// <summary>3.0.8 (lavoro 84, Decisione 96): l'installazione si e' fermata, la console lo sa (nome del PC e motivo, niente
        /// password). Solo se c'e' un codice; se la console non risponde non importa.</summary>
        private static void DiConsole(string motivo)
        {
            if (esitoCodice == "") return;
            try { Sis.Chiama("/api/pc/esito", new { code = esitoCodice, hostname = Environment.MachineName, motivo = motivo.Length > 290 ? motivo.Substring(0, 290) : motivo, da = "msi" }, 15); } catch (Exception) { }
        }

        /// <summary>3.0.8: Windows 10 o piu' nuovo. Environment.OSVersion su .NET Framework senza manifest dice 6.2 anche su
        /// Windows 10: si legge CurrentMajorVersionNumber, che c'e' solo da Windows 10 in poi.</summary>
        private static bool WindowsRecente()
        {
            try
            {
                using (var k = Microsoft.Win32.Registry.LocalMachine.OpenSubKey(@"SOFTWARE\Microsoft\Windows NT\CurrentVersion"))
                    return k != null && Convert.ToInt32(k.GetValue("CurrentMajorVersionNumber") ?? 0) >= 10;
            }
            catch (Exception) { return true; }   // nel dubbio si prova: l'installazione dira' da sola se non va
        }

        // ================================================================ installazione
        private static void Installa()
        {
            var sede = ScegliSede();
            esitoCodice = sede != null && !tecnici ? sede.Codice : "";
            if (!WindowsRecente()) throw new Fermo("Windows troppo vecchio per il programma di assistenza: serve Windows 10 o 11. Non installo niente.");
            if (sede != null && !tecnici) ControllaAltroServer(sede);
            PreparaCartelle();
            // i collegamenti fatti dal comando dell'accesso diretto usano l'icona che sta li': la cartella e' chiusa, il file no.
            // Subito, perche' da qui in poi ci si puo' fermare
            try { Sis.CopiaLeggibile(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "fastmedia.ico"), Icona); } catch (Exception e) { Sis.Scrivi("icona non copiata: " + e.Message); }
            if (sede == null && (File.Exists(RdExe) || File.Exists(FmExe)))
            { Sis.Scrivi("Pacchetto senza sede: un programma di assistenza c'e' gia', non lo tocco"); return; }

            // 3.0.9 (lavoro 90, Decisione 99): se FastmediaAssistenza non si puo' usare (tolto dall'antivirus, ID non letto, password non
            // salvata, programma che non parte) e RustDesk c'e', si torna a RustDesk ufficiale come fa il comando: riacceso con il suo ID,
            // collegato al server, password, registrazione e riga in «Installazioni non riuscite». RustDesk si ferma per sempre solo alla
            // fine, dopo la password e la registrazione di FastmediaAssistenza, e non si disinstalla (lo toglie il giro il giorno dopo)
            var installatoOra = false; var fmPerche = "";
            // 3.0.10 (lavoro 92, Decisione 101): FastmediaAssistenza fermo e disattivato dal controllo giornaliero (ripiego su RustDesk):
            // si guarda prima di installare, perche' reinstallandolo il servizio potrebbe tornare automatico
            var fmDisattivato = !tecnici && File.Exists(FmExe) && Disattivato(FM);
            try { installatoOra = InstallaProgramma(); }
            catch (Fermo e) { if (!PuoRipiegare()) throw; fmPerche = e.Message; }
            if (fmPerche == "" && fmDisattivato && app == FM && File.Exists(FmExe))
            {
                // come il comando: si riattiva e si riprova (RustDesk, se c'e', e' gia' fermo: InstallaMarchio). Se non parte si resta su
                // RustDesk ufficiale acceso (Ripiego) e FastmediaAssistenza torna fermo e disattivato: mai il PC senza programma
                Sis.Scrivi("FastmediaAssistenza era fermo e disattivato (ripiego del controllo giornaliero): lo riattivo e lo riprovo");
                fmRiattivato = true;
                Sis.AvvioServizio(FM, true);
                Sis.AvviaServizio(FM);
                Sis.AspettaServizio(FM);
                var sf = Sis.Servizio(FM);
                if ((sf == null || sf.Status != System.ServiceProcess.ServiceControllerStatus.Running) && PuoRipiegare())
                    fmPerche = "il servizio di FastmediaAssistenza non parte (era fermo dopo un ripiego del controllo giornaliero)";
            }
            var cfg = sede == null ? "" : sede.Config();
            var id = "";
            if (fmPerche == "" && app == RD && File.Exists(RdExe) && !File.Exists(FmExe) && RdDisattivato())
            {
                // RustDesk lasciato fermo da un passaggio di prima e FastmediaAssistenza che non c'e' piu': si riaccende
                Sis.Scrivi("RustDesk era fermo e disattivato e FastmediaAssistenza non c'e': lo riaccendo");
                RiaccendiUfficiale();
            }
            if (fmPerche == "") SeSparito();
            if (fmPerche == "")
            {
                CreaServizioSeManca();
                Sis.AspettaServizio(app);
                if (Sis.Servizio(app) == null) Sis.Scrivi("servizio " + app + " assente anche dopo l'installazione: la password non si potra' salvare");
                if (sede != null && (installatoOra || Sis.LeggiFile(SegnoConfig) != cfg)) Configura(sede, cfg);
                id = togliUfficiale ? AspettaIdVecchio() : Sis.LeggiId(exe, 15);
                if (PuoRipiegare() && (!File.Exists(FmExe) || id == ""))
                    fmPerche = File.Exists(FmExe) ? "il programma non risponde (ID non letto)" : "il programma e' sparito subito dopo l'installazione";
                if (fmPerche == "") SeSparito();
            }
            if (fmPerche == "") ControllaId(id);
            if (sede != null) Ricorda(sede.Testo);
            var conAccesso = sede != null && sede.Codice != "" && !tecnici;
            if (fmPerche == "" && conAccesso)
                // se la rete non c'e' il programma resta installato: si riapre l'MSI o si usa il comando della console
                try
                {
                    if (!AccessoDiretto(sede) && PuoRipiegare())
                        fmPerche = File.Exists(FmExe) ? "password non salvata o ID non letto da FastmediaAssistenza" : "il programma e' sparito mentre si impostava la password";
                }
                catch (Exception e) { Sis.Scrivi("accesso diretto non riuscito: " + Sis.TestoErrore(e)); }
            if (fmPerche == "") SeSparito();
            if (fmPerche == "" && PuoRipiegare())
            {
                // ultimo controllo prima di fermare RustDesk: FastmediaAssistenza c'e' e gira
                Sis.AspettaServizio(FM);
                var s = Sis.Servizio(FM);
                if (!File.Exists(FmExe) || s == null || s.Status != System.ServiceProcess.ServiceControllerStatus.Running)
                    fmPerche = File.Exists(FmExe) ? "il servizio di FastmediaAssistenza non parte" : "il programma e' sparito dopo la registrazione";
            }
            if (fmPerche != "") Ripiego(sede, cfg, fmPerche, conAccesso);
            else
            {
                Parcheggia();
                // 3.0.10: FastmediaAssistenza di nuovo in uso, RustDesk fermo: il segno del ripiego non vale piu'
                if (fmRiattivato) Sis.Togli(SegnoRipiego);
            }
            Collegamenti();
            if (sede == null) Sis.Scrivi("Installato senza sede: per collegarlo usa il comando dell'accesso diretto o l'MSI della pagina download");
            Sis.Scrivi("Fatto. ID di questo computer: " + Sis.LeggiId(exe, 3));
        }

        private static void PreparaCartelle()
        {
            Sis.BlindaCartella(Sis.Stato);
            Sis.TempProtetta();
        }

#if PROVE
        /// <summary>Per le prove: prepara le cartelle come «installa», poi scrive nel registro la cartella temporanea che vede un
        /// programma lanciato da noi. Se c'e' C:\ProgramData\Fastmedia-di-un-utente, compare al posto della nostra proprio
        /// fra il controllo e la creazione.</summary>
        private static void ProvaCartelle()
        {
            var altra = Sis.Stato + "-di-un-utente";
            if (Directory.Exists(altra)) Sis.PrimaDiCreare = () => Directory.Move(altra, Sis.Stato);
            PreparaCartelle();
            Sis.Scrivi("prova temp: " + Sis.Leggi(Path.Combine(Sis.Windows, @"System32\cmd.exe"), "/d /c echo %TEMP%;%TMP%"));
        }
#endif

        /// <summary>Precedenza: riga di msiexec (FMSEDE=...), nome del file, valore ricordato sul PC (riparazione), GENERICO=1
        /// (nessun server), e per ultimo il server Fastmedia dentro l'MSI (3.0.6, Decisione 88: nome senza «-licensed-»).</summary>
        private static Sede ScegliSede()
        {
            // la sede scelta ora: dal parametro FMSEDE, se no dal nome del file (niente dei due = null)
            Sede nuova = null;
            var riga = Arg("sede");
            if (riga != "")
            {
                nuova = Sede.NomeConSede(riga) ? Sede.DalNome(riga) : Sede.DalTesto(riga);
                if (nuova == null) throw new Fermo("FMSEDE non valido: copialo di nuovo dalla console.");
            }
            else
            {
                var msi = Arg("msi");
                if (Sede.NomeConSede(msi))
                {
                    nuova = Sede.DalNome(msi);
                    if (nuova == null) throw new Fermo("Il nome del file e' rovinato (" + SenzaSede(Path.GetFileName(msi)) + "): scaricalo di nuovo e non cambiargli nome.");
                }
            }
            // la sede di un'installazione precedente
            Sede ricordata;
            using (var b = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Registry64))
            using (var k = b.OpenSubKey(ChiaveRegistro))
                ricordata = k == null ? null : Sede.DalTesto(Convert.ToString(k.GetValue(NomeRicordo) ?? ""));
            if (nuova == null)
            {
                if (ricordata != null) { Sis.Scrivi("Sede ricordata da un'installazione precedente"); return ricordata; }
                if (Arg("generico") == "1") return null;
                // 3.0.6: nel nome non c'e' un server (Fastmedia-Tecnici.msi, Fastmedia-Assistenza.msi): quello Fastmedia
                // scritto in questo programma. Mai un server preso da altrove
                Sis.Scrivi("Nel nome del file non c'e' un server: uso il server Fastmedia (" + Sede.FM_HOST + ")");
                return Sede.Fastmedia("", tecnici);
            }
            // Cambiare il server di un PC gia' installato spetta a un amministratore. Chi non lo e' non puo' arrivare fin
            // qui: una riparazione o reinstallazione la ferma prima l'MSI (azione FmSoloAdmin), e FMSEDE non e' fra le
            // proprieta' che un utente normale puo' passare (SecureCustomProperties). Questo e' solo un promemoria.
            return nuova;
        }

        private static string NomeRicordo { get { return tecnici ? "SedeTecnici" : "Sede"; } }

        private static void Ricorda(string testo)
        {
            using (var b = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Registry64))
            {
                // il testo contiene il codice dell'accesso diretto: lo leggono solo SYSTEM e gli amministratori. I permessi si
                // mettono prima di scrivere, e si riscrivono se la chiave c'era gia'
                var p = new RegistrySecurity();
                p.SetAccessRuleProtection(true, false);
                foreach (var t in new[] { WellKnownSidType.LocalSystemSid, WellKnownSidType.BuiltinAdministratorsSid })
                    p.AddAccessRule(new RegistryAccessRule(new SecurityIdentifier(t, null), RegistryRights.FullControl, InheritanceFlags.ContainerInherit, PropagationFlags.None, AccessControlType.Allow));
                b.CreateSubKey(ChiaveRegistro, RegistryKeyPermissionCheck.ReadWriteSubTree, p).Dispose();
                using (var k = b.OpenSubKey(ChiaveRegistro, RegistryKeyPermissionCheck.ReadWriteSubTree, RegistryRights.FullControl))
                {
                    k.SetAccessControl(p);
                    k.SetValue(NomeRicordo, testo);
                }
            }
        }

        // ---------------------------------------------------------------- Decisioni 55, 56 e 58
        private static void ControllaAltroServer(Sede sede)
        {
            var trovati = new List<KeyValuePair<string, string>>();   // chiave, indirizzo
            var dubbio = false;
            foreach (var n in new[] { RD, FM })
            {
                if (!File.Exists(n == RD ? RdExe : FmExe)) continue;
                // 3.0.4: senza la configurazione del servizio si leggono i profili, ma solo i file davvero dei loro utenti
                var fs = Path.Combine(Sis.RoamingServizio[0], n, "config", n + "2.toml");
                var testi = File.Exists(fs) ? new List<Tuple<string, bool>> { Tuple.Create(Sis.LeggiFile(fs), true) } : Sis.LeggiProfili(n);
                foreach (var x in testi)
                {
                    if (x.Item1 == null) { dubbio = true; continue; }   // 3.0.5: file che non si legge = dubbio
                    var t = x.Item1;
                    var k = Regex.Match(t, "(?m)^\\s*key\\s*=\\s*['\"]([^'\"]*)['\"]").Groups[1].Value;
                    var h = Regex.Match(t, "(?m)^\\s*custom-rendezvous-server\\s*=\\s*['\"]([^'\"]*)['\"]").Groups[1].Value;
                    if (k == "") continue;
                    if (x.Item2) trovati.Add(new KeyValuePair<string, string>(k, h));
                    // 3.0.5 (Decisione 86): file non certo che indica un altro server: nel dubbio ci si ferma. Non vale come «gia' nostro»
                    // e la sua chiave non va alla console
                    else if (k != sede.Chiave && !Regex.Replace(h, ":[0-9]+\\z", "").Equals(sede.Host, StringComparison.OrdinalIgnoreCase)) dubbio = true;
                }
            }
            var giaNostro = trovati.Any(t => t.Key == sede.Chiave);
            var altri = trovati.Where(t => t.Key != sede.Chiave).ToList();
            if (altri.Count > 0)
            {
                string[] nostre = new string[0], tolte = new string[0]; var risposto = false;
                try
                {
                    var r = Sis.Chiama("/api/pc/msi-server", new { chiave = sede.Chiave, altre = altri.Select(t => t.Key).Distinct().ToArray() }, 30);
                    nostre = Sis.Elenco(r, "nostre"); tolte = Sis.Elenco(r, "tolte"); risposto = true;
                }
                catch (Exception e) { Sis.Scrivi("la console non dice se il server di prima e' nostro (" + Sis.TestoErrore(e) + "): non sposto il PC"); }
                foreach (var t in altri)
                {
                    if (tolte.Contains(t.Key)) continue;   // server nostro eliminato: il PC si sposta (Decisione 58)
                    var stessoIndirizzo = Regex.Replace(t.Value, ":[0-9]+\\z", "").Equals(sede.Host, StringComparison.OrdinalIgnoreCase);
                    if (nostre.Contains(t.Key) || stessoIndirizzo) { giaNostro |= risposto; continue; }
                    var dove = t.Value != "" ? t.Value : "un server con un'altra chiave";
                    if (sede.Codice != "")
                        try { Sis.Chiama("/api/pc/server-sconosciuto", new { code = sede.Codice, hostname = Environment.MachineName, key = t.Key, host = Regex.Replace(t.Value, ":[0-9]+\\z", "") }, 15); } catch (Exception) { }
                    throw new Fermo("Questo PC e' gia' collegato a un altro server RustDesk (" + dove + "): non lo sposto. Usa il comando dell'accesso diretto (o l'MSI) di quel server, dalla sua pagina in console. Se era un nostro server eliminato: in console, Server dedicati, premi 'Era un nostro server' e riapri il file.");
                }
            }
            if (dubbio)
                throw new Fermo("In un profilo utente di questo PC c'e' una configurazione di RustDesk che potrebbe indicare un altro server, ma non riesco a capire se e' davvero di quell'utente: nel dubbio non sposto il PC. Avvisa Fastmedia: si controlla a mano.");
            if (!sede.Interna || sede.Codice == "" || giaNostro) return;
            for (var t = 1; ; t++)   // all'avvio del PC (GPO, Intune) la rete puo' non essere ancora pronta
                try
                {
                    var f = Sis.Voce(Sis.Chiama("/api/pc/controlla", new { code = sede.Codice, hostname = Environment.MachineName }, 30), "ferma");
                    if (f != "") throw new Fermo(f);
                    return;
                }
                catch (Fermo) { throw; }
                catch (Exception e)
                {
                    if (t == 3) throw new Fermo("Non riesco a controllare questo PC con la console (" + Sis.TestoErrore(e) + "): non installo niente, riprova tra poco.");
                    Sis.Pausa(20);
                }
        }

        // ---------------------------------------------------------------- programma (Decisione 52, lavoro 59)
        private static void Usa(string nome) { app = nome; exe = nome == RD ? RdExe : FmExe; }

        private static string Setup()
        {
            var f = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, Path.GetFileName(Arg("programma")));
            if (!File.Exists(f) || !Sis.Sha256(f).Equals(Arg("impronta"), StringComparison.OrdinalIgnoreCase))
                throw new Fermo("Il programma nel pacchetto non e' quello originale (impronta diversa): non installo niente, avvisa Fastmedia.");
            return f;
        }

        private static bool InstallaProgramma()
        {
            var release = Arg("release");   // piena solo nel pacchetto col programma col marchio
            var cera = File.Exists(RdExe) || File.Exists(FmExe);
            // mai i due programmi insieme: avrebbero lo stesso ID. Il pacchetto dei tecnici col RustDesk ufficiale serve a chi vuole
            // proprio quello: se c'e' FastmediaAssistenza ci si ferma e lo si dice, senza toccare niente
            if (tecnici && release == "" && File.Exists(FmExe))
                throw new Fermo("Su questo PC c'e' FastmediaAssistenza. Per tornare a RustDesk disinstalla prima FastmediaAssistenza da App installate, poi riapri questo file.");
            var conMarchio = release != "" || File.Exists(FmExe);
            if (conMarchio && File.Exists(RdExe))
            {
                // RustDesk si toglie solo se alla fine FastmediaAssistenza ha lo stesso ID; nel dubbio si resta su RustDesk
                idVecchio = Sis.LeggiId(RdExe, 5);
                var c = File.Exists(FmExe);
                var idFm = c ? Sis.LeggiId(FmExe) : "";
                if (idVecchio == "" || c && idFm != idVecchio)
                {
                    Sis.Scrivi("Resto su RustDesk: " + (idVecchio == "" ? "ID di RustDesk non leggibile" : "FastmediaAssistenza c'e' gia' con un altro ID (" + idFm + ", RustDesk " + idVecchio + ")") + ". Avvisa Fastmedia.");
                    conMarchio = false; idVecchio = "";
                }
                else { togliUfficiale = true; migra = !c; }
            }
            Usa(conMarchio ? FM : RD);
            return conMarchio ? InstallaMarchio(release, cera) : InstallaUfficiale(release);
        }

        private static bool InstallaUfficiale(string release)
        {
            var nuova = Version.Parse(Arg("versione"));
            var cera = File.Exists(RdExe);
            var installata = cera ? Sis.VersioneFile(RdExe) : null;
            if (installata != null && installata >= nuova) return false;
            if (release != "") { Sis.Scrivi("RustDesk resta la versione '" + installata + "' (questo MSI contiene FastmediaAssistenza)"); return false; }
            var setup = Setup();
            Sis.Scrivi("Installo RustDesk " + nuova + " (prima: '" + installata + "')");
            Sis.InstallaSilenzioso(setup, RdExe, RD);
            if (!File.Exists(RdExe)) throw new Fermo("installazione di RustDesk non riuscita");
            var ora = Sis.VersioneFile(RdExe);
            var aggiornato = ora != null && ora >= nuova;
            // Decisione 52: alla disinstallazione si toglie RustDesk solo se prima non c'era
            if (aggiornato && !cera) File.WriteAllText(SegnoRd, nuova.ToString());
            if (!aggiornato) Sis.Scrivi("RustDesk non si e' aggiornato (forse installato con un pacchetto MSI): resta la versione " + ora);
            return true;
        }

        private static bool InstallaMarchio(string release, bool cera)
        {
            var installato = release != "" && (!File.Exists(FmExe) || Sis.LeggiFile(SegnoRelease) != release);
            if (installato)
            {
                string setup;
                try { setup = Setup(); } catch (Fermo) { togliUfficiale = false; throw; }   // RustDesk non e' ancora stato toccato
                Sis.Scrivi("Programma di assistenza FastmediaAssistenza " + release);
                try
                {
                    if (migra) CopiaConfigurazione();
                    Sis.InstallaSilenzioso(setup, FmExe, FM);
                    if (!File.Exists(FmExe)) throw new InvalidOperationException("il programma non c'e' dopo l'installazione");
                }
                catch (Exception e)
                {
                    if (migra) RimettiUfficiale();
                    throw new Fermo("Installazione di FastmediaAssistenza non riuscita (" + e.Message + ")" + (migra ? ": RustDesk resta com'era." : "."));
                }
                File.WriteAllText(SegnoRelease, release);
                if (!cera) File.WriteAllText(SegnoFm, release);   // si toglie disinstallando solo se prima non c'era niente
            }
            if (togliUfficiale && !migra) FermaUfficiale();
            return installato;
        }

        private static void FermaUfficiale()
        {
            Sis.AvvioServizio(RD, false);
            Sis.FermaServizio(RD);
            Sis.Chiudi("rustdesk");
        }

        private static void Configura(Sede sede, string cfg)
        {
            Sis.Scrivi("Collego il programma al server " + sede.Host);
            var usa = cfg;
            // 3.0.12 (lavoro 110 della console): PC di un tecnico, che ha la console come «Server API» (rubrica, «Accedi», Microsoft).
            // Resta la console, come fa il comando dell'accesso diretto dal lavoro 109: se no il tecnico non entra piu'. Solo per il server
            // Fastmedia (un server dedicato sposta il PC come sempre) e non nel pacchetto dei tecnici, che la console la mette gia'.
            // Nel segno della configurazione resta quella della sede: una riparazione non rifa' niente
            if (sede.Interna && !tecnici && DiUnTecnico(sede))
            {
                usa = new Sede { Host = sede.Host, Chiave = sede.Chiave, Api = Sede.FM_CONSOLE }.Config();   // la console di oggi (Decisione 57)
                Sis.Scrivi("E' il PC di un tecnico: la rubrica e l'accesso alla console restano.");
            }
            Sis.Leggi(exe, "--config " + usa);
            Sis.Pausa(2);
            Sis.RiavviaServizio(app);
            File.WriteAllText(SegnoConfig, cfg);
        }

        /// <summary>3.0.12 (lavoro 110): il «Server API» del programma e' un indirizzo della console? Tutti i suoi nomi: quello di oggi
        /// (Sede.FM_CONSOLE; Sis.Console e' lo stesso, tranne nella build di prova) e quello vecchio sullo stesso server, porta 8443
        /// (Decisione 57: resta acceso). Tre letture come il comando: subito dopo il riavvio del servizio la risposta puo' essere vuota.</summary>
        private static bool DiUnTecnico(Sede sede)
        {
            var nomi = new[] { Sis.Console, Sede.FM_CONSOLE, "https://" + Sede.FM_HOST + ":8443", "https://" + sede.Host + ":8443" }
                .Select(n => n.TrimEnd('/')).ToArray();
            var ora = "";
            for (var k = 0; k < 3 && ora == "" && File.Exists(exe); k++)
            {
                if (k > 0) Sis.Pausa(2);
                var righe = Sis.Leggi(exe, "--option api-server").Split('\n').Select(r => r.Trim()).Where(r => r != "").ToArray();
                ora = righe.Length > 0 ? righe[righe.Length - 1].TrimEnd('/') : "";
            }
            var si = ora != "" && nomi.Contains(ora, StringComparer.OrdinalIgnoreCase);
            Sis.Scrivi("Server API del programma: " + (ora == "" ? "nessuno" : si ? "la console" : "un altro"));
            return si;
        }

        /// <summary>3.0.9: si puo' tornare a RustDesk ufficiale? Solo nel passaggio da RustDesk (c'e' ancora, col suo servizio) e se
        /// FastmediaAssistenza l'ha messo questo MSI o non c'e' piu'. FastmediaAssistenza che c'era gia' e c'e' ancora resta com'e'
        /// (Decisione 99, punto 5); un pacchetto rovinato (impronta diversa) si ferma prima di toccare RustDesk.</summary>
        private static bool PuoRipiegare()
        {
            return !tecnici && togliUfficiale && File.Exists(RdExe) && Sis.Servizio(RD) != null && (migra || !File.Exists(FmExe) || fmRiattivato);
        }

        /// <summary>3.0.9: FastmediaAssistenza sparito (antivirus) dove non c'e' un RustDesk da rimettere (PC senza programmi): ci si
        /// ferma (1603) e la console lo sa, invece di dire «fatto» con il PC senza programma di assistenza.</summary>
        private static void SeSparito()
        {
            if (app != FM || File.Exists(FmExe) || PuoRipiegare()) return;
            if (togliUfficiale) RimettiUfficiale();   // per esempio tecnici: RustDesk fermato dal passaggio torna com'era
            throw new Fermo("FastmediaAssistenza non c'e' piu' dopo l'installazione (tolto dall'antivirus?) e qui non si puo' passare a RustDesk ufficiale (PC senza RustDesk o MSI dei tecnici). Aggiungere la regola Kaspersky (docs/kaspersky.md) e riaprire l'MSI, o usare il comando dell'accesso diretto.");
        }

        private static bool RdDisattivato() { return Disattivato(RD); }

        private static bool Disattivato(string servizio)
        {
            try
            {
                using (var b = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Registry64))
                using (var k = b.OpenSubKey(@"SYSTEM\CurrentControlSet\Services\" + servizio))
                    return k != null && Convert.ToInt32(k.GetValue("Start") ?? 0) == 4;   // 4 = disattivato
            }
            catch (Exception) { return false; }
        }

        /// <summary>RustDesk automatico e avviato, col vassoio all'avvio di Windows; via il segno del passaggio.</summary>
        private static void RiaccendiUfficiale()
        {
            Sis.AvvioServizio(RD, true);
            Sis.AvviaServizio(RD);
            try { if (File.Exists(RdExe) && !File.Exists(Vassoio) && Directory.Exists(Path.GetDirectoryName(Vassoio))) Collegamento.Crea(Vassoio, RdExe, "RustDesk", "", "--tray"); }
            catch (Exception e) { Sis.Scrivi("avvio automatico di RustDesk non rimesso: " + e.Message); }
            Sis.Togli(SegnoFermo);
        }

        /// <summary>3.0.9: FastmediaAssistenza non si puo' usare. Via quello messo ora (mai due programmi con lo stesso ID), RustDesk
        /// ufficiale riacceso con il suo ID, collegato al server, password e registrazione; la console lo sa (regola Kaspersky).</summary>
        private static void Ripiego(Sede sede, string cfg, string perche, bool conAccesso)
        {
            var motivo = "Installato RustDesk ufficiale al posto di FastmediaAssistenza, probabilmente tolto dall'antivirus: aggiungere la regola Kaspersky (docs/kaspersky.md) e riaprire l'MSI. Motivo: " + perche;
            Sis.Scrivi("ATTENZIONE: " + motivo);
            Sis.FermaServizio(FM);
            Sis.Chiudi(FM);
            RispegniMarchio();
            if (migra && File.Exists(FmExe)) { Sis.Disinstalla(FmExe); for (var i = 0; i < 60 && File.Exists(FmExe); i++) Sis.Pausa(2); }
            if (migra) { foreach (var d in creati) Sis.TogliCartella(d); Sis.Togli(SegnoRelease); Sis.Togli(SegnoFm); }
            if (!File.Exists(FmExe))
            {
                // resti di FastmediaAssistenza senza programma: servizio, voce in App installate, cartella
                if (Sis.Servizio(FM) != null) Sis.Sc("delete " + FM);
                try { using (var b = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Registry64)) b.DeleteSubKeyTree(@"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\" + FM, false); } catch (Exception) { }
                Sis.TogliCartella(Path.GetDirectoryName(FmExe));
                Sis.Togli(SegnoRelease); Sis.Togli(SegnoFm);
            }
            togliUfficiale = false; migra = false;
            Usa(RD);
            RiaccendiUfficiale();
            if (sede != null) Configura(sede, cfg);
            DiConsole(motivo);
            if (!conAccesso) return;
            try { if (!AccessoDiretto(sede)) Sis.Scrivi("RustDesk ufficiale acceso ma la password non e' stata salvata: riapri l'MSI tra qualche minuto o avvisa Fastmedia."); }
            catch (Exception e) { Sis.Scrivi("accesso diretto non riuscito: " + Sis.TestoErrore(e)); }
        }

        /// <summary>Da RustDesk a FastmediaAssistenza: la configurazione copiata col nome nuovo tiene lo stesso ID.</summary>
        private static void CopiaConfigurazione()
        {
            Sis.Scrivi("Passo da RustDesk a FastmediaAssistenza tenendo lo stesso ID (" + idVecchio + ")");
            FermaUfficiale();
            Sis.Pausa(2);
            // Solo le cartelle dei servizi, dove un utente normale non scrive: ID, chiave, server e password stanno li'. Nelle
            // cartelle degli utenti SYSTEM non scrive e non cancella niente: li' un utente puo' scambiare cartelle e
            // collegamenti mentre si copia. Il programma nuovo prende l'ID dal servizio, come in un'installazione nuova;
            // le preferenze personali di RustDesk (lingua, tema, elenco recenti) non passano.
            foreach (var r in Sis.RoamingServizio)
            {
                string radDa = Path.Combine(r, RD), da = Path.Combine(radDa, "config"), radA = Path.Combine(r, FM), a = Path.Combine(radA, "config");
                if (!Directory.Exists(da) || File.Exists(Path.Combine(a, FM + ".toml"))) continue;
                if (new[] { r, radDa, da }.Any(Sis.Collegamento) || new[] { radA, a }.Any(x => Directory.Exists(x) && Sis.Collegamento(x)))
                { Sis.Scrivi("Salto " + da + " (collegamento inatteso)"); continue; }
                if (!Directory.Exists(radA)) creati.Add(radA);
                Directory.CreateDirectory(a);
                foreach (var f in Directory.GetFiles(da, RD + "*").Where(f => !Sis.Collegamento(f)))
                    File.Copy(f, Path.Combine(a, FM + Path.GetFileName(f).Substring(RD.Length)), true);
            }
        }

        private static void RimettiUfficiale()
        {
            RispegniMarchio();
            if (migra)
            {
                if (File.Exists(FmExe)) Sis.Disinstalla(FmExe);
                foreach (var d in creati) Sis.TogliCartella(d);
                Sis.Togli(SegnoRelease);
            }
            RiaccendiUfficiale();
        }

        /// <summary>3.0.10: FastmediaAssistenza riattivato qui (era fermo dopo un ripiego del controllo giornaliero) e si torna a RustDesk:
        /// di nuovo fermo e disattivato, come l'aveva lasciato il controllo (mai due programmi accesi con lo stesso ID).</summary>
        private static void RispegniMarchio()
        {
            if (!fmRiattivato) return;
            fmRiattivato = false;
            if (!File.Exists(FmExe)) return;
            Sis.FermaServizio(FM);
            Sis.Chiudi(FM);
            Sis.AvvioServizio(FM, false);
        }

        /// <summary>MSI 3.0.4 (voce msi-unico-id-presto): subito dopo il riavvio del servizio «--get-id» puo' dare per qualche secondo un
        /// ID diverso da quello vero (la 3.0.3 si fermava al primo lancio 2 volte su 3). Si aspetta il servizio e si rilegge per
        /// un minuto al massimo finche' non torna l'ID di RustDesk; solo allora, se e' ancora diverso, si torna indietro.</summary>
        private static string AspettaIdVecchio()
        {
            Sis.AspettaServizio(app);
            var id = "";
            for (var i = 0; i < 30; i++)
            {
                Sis.Pausa(2);
                id = Sis.LeggiId(exe, 1);
                if (id == idVecchio) { if (i > 0) Sis.Scrivi("ID giusto dopo " + (2 * i + 2) + " secondi"); return id; }
            }
            Sis.Scrivi("ID riletto per un minuto: " + (id == "" ? "non leggibile" : id) + " (RustDesk aveva " + idVecchio + ")");
            return id;
        }

        /// <summary>ID di FastmediaAssistenza diverso da quello di RustDesk: RustDesk torna com'era e ci si ferma (la console lo sa
        /// dalla riga in «Installazioni non riuscite», DiConsole in Main).</summary>
        private static void ControllaId(string id)
        {
            if (!togliUfficiale) return;
            if (id == "" || id != idVecchio)
            {
                RimettiUfficiale();
                togliUfficiale = false;
                throw new Fermo("Dopo il passaggio a FastmediaAssistenza l'ID non e' piu' quello di RustDesk (" + idVecchio + ", ora " + id + "): rimesso RustDesk com'era, PC non registrato. Avvisa Fastmedia.");
            }
        }

        /// <summary>3.0.9 (lavoro 90, Decisione 99): FastmediaAssistenza e' a posto (stesso ID, password, registrazione). RustDesk non si
        /// disinstalla piu' qui: resta installato ma fermo e disattivato, senza avvio automatico del vassoio. Il controllo giornaliero lo
        /// toglie dal giorno dopo se FastmediaAssistenza funziona, se no lo riaccende.</summary>
        private static void Parcheggia()
        {
            if (!togliUfficiale) return;
            togliUfficiale = false;   // da qui FastmediaAssistenza e' a posto: non si torna piu' indietro
            if (!File.Exists(RdExe)) return;
            Sis.Scrivi("RustDesk resta installato ma fermo e disattivato: lo toglie il controllo giornaliero dal giorno dopo, se FastmediaAssistenza funziona");
            FermaUfficiale();
            try { if (File.Exists(Vassoio) && Collegamento.Punta(Vassoio).Equals(RdExe, StringComparison.OrdinalIgnoreCase)) Sis.Togli(Vassoio); } catch (Exception) { }
            // una volta sola: rilanciando l'MSI la data resta quella del primo passaggio (se no RustDesk non si toglierebbe mai). La
            // cartella e' chiusa agli utenti normali (PreparaCartelle)
            if (!(File.Exists(SegnoFermo) && Regex.IsMatch(Sis.LeggiFile(SegnoFermo), "^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z")))
                try { Sis.Togli(SegnoFermo); File.WriteAllText(SegnoFermo, DateTime.UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", System.Globalization.CultureInfo.InvariantCulture) + " " + idVecchio); }
                catch (Exception e) { Sis.Scrivi("segno del passaggio non scritto: " + e.Message); }
            Sis.AvviaServizio(app);
        }

        private static void CreaServizioSeManca()
        {
            // «servizio fermato» nelle impostazioni di RustDesk cancella il servizio: lo si ricrea come fa RustDesk
            if (!File.Exists(exe) || Sis.Servizio(app) != null) return;
            Sis.Scrivi(app + " senza il suo servizio di Windows: lo creo");
            Sis.Sc("create " + app + " binPath= \"\\\"" + exe + "\\\" --service\" start= auto DisplayName= \"" + app + " Service\"");
            Sis.AvviaServizio(app);
        }

        // ---------------------------------------------------------------- accesso diretto dei tecnici
        private static string PasswordCasuale()
        {
            const string lettere = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789";
            var b = new byte[1]; var p = new StringBuilder();
            using (var g = RandomNumberGenerator.Create())
                while (p.Length < 20) { g.GetBytes(b); if (b[0] < 256 - 256 % lettere.Length) p.Append(lettere[b[0] % lettere.Length]); }
            return p.ToString();
        }

        /// <summary>Password permanente e registrazione in console. 3.0.9: false se la password non e' stata salvata (o manca il
        /// servizio): con FastmediaAssistenza appena messo si torna a RustDesk ufficiale.</summary>
        private static bool AccessoDiretto(Sede sede)
        {
            Sis.Scrivi("Attivo l'accesso diretto dei tecnici");
            if (Sis.Servizio(app) == null) { Sis.Scrivi("servizio di " + app + " assente: accesso diretto non attivato, avvisa Fastmedia"); return false; }
            var pw = PasswordCasuale();
            var file = Sis.RoamingServizio.Select(r => Path.Combine(r, app, "config", app + ".toml")).ToArray();
            var salvata = false; var detto = "";
            for (var k = 0; k < 4 && !salvata && File.Exists(exe); k++)   // 3.0.9: programma sparito (antivirus) = inutile riprovare
            {
                // «Done!» = il servizio ha salvato la password; se non scrive niente si guarda se il suo file e' cambiato
                Sis.AspettaServizio(app);
                Sis.Pausa(2 + 2 * k);
                var prima = file.Select(File.GetLastWriteTimeUtc).ToArray();
                detto = Sis.Leggi(exe, "--password " + pw);
                if (detto.Contains("Done!")) salvata = true;
                else if (detto == "") { Sis.Pausa(3); salvata = !file.Select(File.GetLastWriteTimeUtc).SequenceEqual(prima); }
                if (!salvata) Sis.Scrivi("La password non risulta salvata da " + app + " (" + detto + "), riprovo");
            }
            if (!salvata) { Sis.Scrivi(app + " non ha salvato la password: non la comunico alla console (non funzionerebbe). Riapri l'MSI tra qualche minuto o avvisa Fastmedia."); return false; }
            // 3.0.9: programma sparito durante la password (antivirus): il file del servizio puo' essere cambiato lo stesso, ma la
            // password non vale niente (giro 50116830071: registrato due volte, FastmediaAssistenza e poi RustDesk)
            if (!File.Exists(exe)) { Sis.Scrivi(app + " e' sparito mentre si impostava la password: non la comunico alla console"); return false; }
            Sis.RiavviaServizio(app);
            Sis.Pausa(2);
            var id = Sis.LeggiId(exe, 15);
            if (id == "") { Sis.Scrivi(app + " non dice il suo ID: non registro il PC in console"); return false; }   // 3.0.9
            var segreto = Regex.Replace(Sis.LeggiFile(FileSegreto), "[^A-Za-z0-9_-]", "");
            // «script»: la console puo' aggiungere lo script del controllo giornaliero, solo se e' acceso per quel cliente
            var r2 = Sis.Chiama("/api/pc/registra", new { code = sede.Codice, id = id, password = pw, hostname = Environment.MachineName, old_id = "", segreto = segreto, info = Dati.Raccogli(), script = "msi", programma = app }, 100);
            var nuovo = Sis.Voce(r2, "segreto");
            if (nuovo != "") { Directory.CreateDirectory(Sis.CartellaSegreta); File.WriteAllText(FileSegreto, nuovo); }
            // 3.0.11 (lavoro 101 della console, Decisione 107): PC della pagina download in attesa di conferma di un tecnico
            var attesa = Sis.Voce(r2, "attesa") == "True";
            if (attesa)
            {
                Sis.Scrivi("Accesso diretto in attesa di conferma di un tecnico Fastmedia: fino ad allora per entrare serve la password che legge chi e' davanti al PC");
                Sis.Scrivi("Il controllo giornaliero del PC (se Fastmedia lo usa per il tuo cliente) arriva riaprendo l'MSI dopo la conferma");
            }
            else Sis.Scrivi("Accesso diretto attivo: i tecnici Fastmedia entrano dalla loro rubrica");
            ControlloGiornaliero(Sis.Voce(r2, "giro") == "True" ? Sis.Voce(r2, "giro_script") : "", id, attesa);
            return true;
        }

        /// <summary>Solo per i clienti che lo hanno acceso in console (spento di default): script leggibile accanto al
        /// segreto del PC e attivita' visibile in «Utilita' di pianificazione», come fa il comando dell'accesso diretto.</summary>
        private static void ControlloGiornaliero(string script, string id, bool attesa = false)
        {
            var file = Path.Combine(Sis.CartellaSegreta, "giro.ps1");
            var sch = Path.Combine(Sis.Windows, @"System32\schtasks.exe");
            // 3.0.11 (lavoro 101): tolto come prima; se il PC e' tornato in attesa di conferma lo dice
            if (script == "") { if (File.Exists(file)) { TogliAttivita(); Sis.Togli(file); Sis.Scrivi(attesa ? "Controllo giornaliero del PC tolto: il PC e' in attesa di conferma di un tecnico Fastmedia" : "Controllo giornaliero del PC tolto (spento per questo cliente)"); } return; }
            try
            {
                Directory.CreateDirectory(Sis.CartellaSegreta);
                File.WriteAllText(file, script, new UTF8Encoding(true));
                File.WriteAllText(Path.Combine(Sis.CartellaSegreta, "pc-id.txt"), id);
                // 3.0.8 (lavoro 84, Decisione 96): ogni 6 ore (inizio a caso nelle prossime 6 ore, piu' 30 minuti a caso) e dopo l'avvio
                var ora = DateTime.Now.AddMinutes(new Random().Next(5, 360)).ToString("s");
                var xml = "<?xml version=\"1.0\" encoding=\"UTF-16\"?><Task version=\"1.2\" xmlns=\"http://schemas.microsoft.com/windows/2004/02/mit/task\">" +
                    "<RegistrationInfo><Author>Fastmedia srl</Author><Description>Controllo giornaliero del PC (Fastmedia Assistenza)</Description></RegistrationInfo>" +
                    "<Triggers><TimeTrigger><Repetition><Interval>PT6H</Interval><StopAtDurationEnd>false</StopAtDurationEnd></Repetition><StartBoundary>" + ora + "</StartBoundary><RandomDelay>PT30M</RandomDelay></TimeTrigger>" +
                    "<BootTrigger><Delay>PT15M</Delay></BootTrigger></Triggers>" +
                    "<Principals><Principal id=\"Author\"><UserId>S-1-5-18</UserId><RunLevel>HighestAvailable</RunLevel></Principal></Principals>" +
                    "<Settings><DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries><StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>" +
                    "<StartWhenAvailable>true</StartWhenAvailable><ExecutionTimeLimit>PT1H</ExecutionTimeLimit></Settings>" +
                    "<Actions Context=\"Author\"><Exec><Command>powershell.exe</Command><Arguments>-NoProfile -NonInteractive -ExecutionPolicy Bypass -File \"" + file + "\"</Arguments></Exec></Actions></Task>";
                var tmp = Path.Combine(Sis.CartellaSegreta, "attivita.xml");
                File.WriteAllText(tmp, xml, Encoding.Unicode);
                Sis.Leggi(sch, "/Create /F /TN \"" + AttivitaGiro + "\" /XML \"" + tmp + "\"");
                Sis.Togli(tmp);
                Sis.Leggi(sch, "/Run /TN \"" + AttivitaGiro + "\"");
                Sis.Scrivi("Controllo giornaliero del PC attivo (dati del PC e aggiornamento di RustDesk decisi da Fastmedia)");
            }
            catch (Exception e) { Sis.Scrivi("Controllo giornaliero del PC non attivato: " + e.Message); }
        }

        private static void TogliAttivita()
        {
            Sis.Leggi(Path.Combine(Sis.Windows, @"System32\schtasks.exe"), "/Delete /F /TN \"" + AttivitaGiro + "\"");
        }

        // ---------------------------------------------------------------- cartella dell'MSI fino alla 3.0.6 (lavoro 81)
        private static readonly string CartellaVecchia = Path.Combine(Sis.Programmi, "Fastmedia Assistenza");

        /// <summary>Fino alla 3.0.6 i file dell'MSI stavano in «Fastmedia Assistenza». Aggiornando, Windows Installer toglie i file
        /// ma non la cartella se un programma la tiene come cartella di lavoro (il «--tray» avviato dall'installazione di allora).
        /// Si toglie qui se e' vuota; se e' in uso la toglie Windows al prossimo riavvio. Una cartella con qualcosa dentro, un
        /// collegamento a un'altra cartella o quella da cui stiamo girando non si toccano mai.</summary>
        private static void TogliCartellaVecchia()
        {
            try
            {
                var qui = AppDomain.CurrentDomain.BaseDirectory.TrimEnd('\\');
                if (!Directory.Exists(CartellaVecchia) || string.Equals(qui, CartellaVecchia, StringComparison.OrdinalIgnoreCase)) return;
                if ((new DirectoryInfo(CartellaVecchia).Attributes & FileAttributes.ReparsePoint) != 0) { Sis.Scrivi("Cartella vecchia " + CartellaVecchia + ": e' un collegamento, la lascio"); return; }
                if (Directory.EnumerateFileSystemEntries(CartellaVecchia).Any()) { Sis.Scrivi("Cartella vecchia " + CartellaVecchia + ": non e' vuota, la lascio"); return; }
                try { Directory.Delete(CartellaVecchia, false); Sis.Scrivi("Tolta la cartella vecchia (vuota) " + CartellaVecchia); }
                catch (Exception e)
                {
                    if (Directory.Exists(CartellaVecchia) && !Directory.EnumerateFileSystemEntries(CartellaVecchia).Any() && Sis.TogliAlRiavvio(CartellaVecchia))
                        Sis.Scrivi("Cartella vecchia " + CartellaVecchia + " in uso (" + e.Message + "): Windows la toglie al prossimo riavvio");
                    else Sis.Scrivi("Cartella vecchia " + CartellaVecchia + " non tolta: " + e.Message);
                }
            }
            catch (Exception e) { Sis.Scrivi("Cartella vecchia non controllata: " + e.Message); }
        }

        // ---------------------------------------------------------------- collegamenti (Decisione 59)
        private static readonly string Icona = Path.Combine(Sis.Stato, "fastmedia.ico");
        // un nome solo per clienti e tecnici (Simone, 12/12/2026). I nomi vecchi comprendono quelli messi dall'installazione dei programmi
        private const string NomeCollegamento = "Assistenza Fastmedia";
        private static readonly string[] NomiVecchi = { "Fastmedia Assistenza", "RustDesk Fastmedia", FM, RD };
        private static string[] CartelleCollegamenti
        {
            get { return new[] { Environment.GetFolderPath(Environment.SpecialFolder.CommonPrograms), Environment.GetFolderPath(Environment.SpecialFolder.CommonDesktopDirectory) }; }
        }

        private static void Collegamenti()
        {
            try
            {
                // il programma col marchio ha gia' il logo dentro; per RustDesk si usa la nostra icona
                var icona = app == FM ? "" : Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "fastmedia.ico");
                foreach (var d in CartelleCollegamenti.Where(Directory.Exists))
                    Collegamento.Crea(Path.Combine(d, NomeCollegamento + ".lnk"), exe, "Assistenza remota Fastmedia", icona);
                TogliCollegamentiVecchi();   // solo dopo aver creato quello nuovo: se qualcosa non va ne resta comunque uno
            }
            catch (Exception e) { Sis.Scrivi("collegamenti Fastmedia non creati: " + e.Message); }
        }

        /// <summary>Il collegamento apre uno dei due programmi nella sua cartella di serie? Se apre altro (per esempio un RustDesk del
        /// cliente installato altrove o portatile) o non si riesce a leggere, non e' nostro e non si tocca.</summary>
        private static bool Nostro(string l)
        {
            if (!File.Exists(l)) return false;
            var t = Collegamento.Punta(l);
            return t.Equals(RdExe, StringComparison.OrdinalIgnoreCase) || t.Equals(FmExe, StringComparison.OrdinalIgnoreCase);
        }

        /// <summary>Deve restare un collegamento solo. «... Tray» in Esecuzione automatica non si tocca: e' l'avvio con Windows. Le
        /// cartelle del menu Start si tolgono solo se restano vuote.</summary>
        private static void TogliCollegamentiVecchi()
        {
            foreach (var n in NomiVecchi)
            {
                foreach (var l in CartelleCollegamenti.Select(d => Path.Combine(d, n + ".lnk")).Where(Nostro)) Sis.Togli(l);
                var c = Path.Combine(CartelleCollegamenti[0], n);
                var dentro = Path.Combine(c, n + ".lnk");
                if (!Directory.Exists(c) || File.Exists(dentro) && !Nostro(dentro)) continue;   // cartella di un altro programma
                Sis.Togli(dentro);
                Sis.Togli(Path.Combine(c, "Uninstall " + n + ".lnk"));
                try { if (!Directory.EnumerateFileSystemEntries(c).Any()) Directory.Delete(c); } catch (Exception) { }
            }
        }

        /// <summary>Alla disinstallazione: via il collegamento nostro e quelli di prima. FastmediaAssistenza che resta (aveva preso il
        /// posto del programma del cliente) tiene il suo; un RustDesk del cliente che resta riprende il nome suo.</summary>
        private static void CollegamentiDopo(bool toltoRd, bool toltoFm)
        {
            TogliCollegamentiVecchi();
            if (!toltoFm && File.Exists(FmExe)) return;
            foreach (var d in CartelleCollegamenti) Sis.Togli(Path.Combine(d, NomeCollegamento + ".lnk"));
            if (toltoRd || !File.Exists(RdExe)) return;
            try { foreach (var l in CartelleCollegamenti.Where(Directory.Exists).Select(d => Path.Combine(d, RD + ".lnk")).Where(l => !File.Exists(l))) Collegamento.Crea(l, RdExe, RD, ""); }
            catch (Exception e) { Sis.Scrivi("collegamento di RustDesk non rimesso: " + e.Message); }
        }

        // ================================================================ disinstallazione (mai negli aggiornamenti)
        private static void Disinstalla()
        {
            Sis.Scrivi("Disinstallo");
            // senza una cartella temporanea nostra non si lancia niente come SYSTEM: si tolgono solo le nostre cose
            var pronto = true;
            try { PreparaCartelle(); } catch (Exception e) { pronto = false; Sis.Scrivi("cartella non preparata (" + e.Message + "): il programma di assistenza resta, si toglie da App installate"); }
            TogliAttivita();
            // RustDesk: solo se l'ha messo questo MSI su un PC che non l'aveva, e mai se e' del suo MSI ufficiale (sarebbe un
            // secondo msiexec dentro il nostro)
            var daMsi = false;
            using (var b = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Registry64))
            using (var k = b.OpenSubKey(@"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\RustDesk")) daMsi = k != null && Convert.ToString(k.GetValue("WindowsInstaller")) == "1";
            bool toltoRd = false, toltoFm = false;
            if (pronto && File.Exists(SegnoRd) && !daMsi && File.Exists(RdExe)) { toltoRd = true; Sis.Disinstalla(RdExe); Sis.Scrivi("RustDesk disinstallato"); }
            else Sis.Scrivi("RustDesk lasciato (non installato da questo MSI)");
            Sis.Togli(SegnoRd);
            if (pronto && File.Exists(SegnoFm) && File.Exists(FmExe))
            {
                toltoFm = true;
                Sis.Disinstalla(FmExe);
                for (var i = 0; i < 90 && File.Exists(FmExe); i++) Sis.Pausa(2);   // finisce dopo: prima toglie la stampante remota
                Sis.Scrivi(File.Exists(FmExe) ? "FastmediaAssistenza: disinstallazione avviata, non ancora finita dopo 3 minuti" : "FastmediaAssistenza disinstallato");
                Sis.Togli(SegnoRelease);
            }
            Sis.Togli(SegnoFm);
            Sis.Togli(SegnoConfig);
            CollegamentiDopo(toltoRd, toltoFm);
            using (var b = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Registry64))
            {
                var vuota = false;
                using (var k = b.OpenSubKey(ChiaveRegistro, true))
                    if (k != null) { k.DeleteValue(NomeRicordo, false); vuota = k.ValueCount == 0 && k.SubKeyCount == 0; }
                if (vuota) b.DeleteSubKey(ChiaveRegistro, false);
            }
            // via la cartella, se dentro non c'e' altro: chiusa com'e' nasconderebbe l'icona che ci scarica il comando della
            // console. Se resta, resta anche l'icona che gli utenti possono leggere
            for (var i = 0; i < 10 && Directory.Exists(Sis.Temp); i++) { if (i > 0) Sis.Pausa(1); Sis.TogliCartella(Sis.Temp); }
            if (Directory.Exists(Sis.Stato) && Directory.GetFileSystemEntries(Sis.Stato).All(f => f == Icona)) Sis.TogliCartella(Sis.Stato);
        }
    }
}
