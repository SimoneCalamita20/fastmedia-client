// La sede a cui collegare il PC, letta dal nome del file .msi:
//   Fastmedia-Assistenza-<sede>-licensed-<testo>.msi      (nome lungo: server dedicati, e i file scaricati fino alla 3.0.5)
// <testo> e' base64 «da indirizzi» (senza =) di: segni (1 byte), chiave, indirizzo, api, codice, controllo (4 byte).
// Dalla 3.0.6 (Decisione 88) il server Fastmedia sta qui dentro (Sede.Fastmedia) e il nome puo' essere corto:
//   Fastmedia-Assistenza-licensed-<codice>.msi           (server Fastmedia, <codice> = codice dell'accesso diretto)
//   Fastmedia-Assistenza.msi, Fastmedia-Tecnici.msi       (server Fastmedia, senza codice)
// Il codice e' quello della console (secrets.token_urlsafe(18)): esattamente 24 lettere che tornano 18 byte. Un testo
// lungo non puo' avere 24 lettere (almeno 40), quindi le due forme non si confondono. Il nome lo scrive la console
// (master/app/msi_unico.py). E' un dato non fidato: si accettano solo lettere e lunghezze previste; un testo dopo
// «-licensed-» che non e' ne' l'uno ne' l'altro ferma l'installazione. L'indirizzo della console NON e' nel nome.
using System;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace Fastmedia
{
    internal sealed class Sede
    {
        public string Host = "", Api = "", Chiave = "", Codice = "";
        public bool Interna;      // sede Fastmedia condivisa: prima di installare si chiede alla console (Decisione 56)
        public string Testo = "";

        private const int VERSIONE = 1, F_INTERNA = 16, F_CHIAVE32 = 32, F_CODICE18 = 64, F_API_HOST = 128;

        // Server Fastmedia dentro l'MSI (3.0.6). Gli stessi valori stanno in msi/pacchetti.json («server_fastmedia») e in
        // master/app/msi_unico.json della console: costruisci.py si ferma se non sono uguali. Clienti: API = l'agent del
        // server (come il nome lungo della sede Fastmedia); tecnici: API = la console.
        public const string FM_HOST = "rustdesk.fastmedia.it", FM_CHIAVE = "9qy3Bp31d6iX0HeSnYKLtrLy9hZ0YVmU9Pr8OVnKxxc=",
            FM_API = "https://rustdesk.fastmedia.it", FM_CONSOLE = "https://support.fastmedia.it";

        /// <summary>Il server Fastmedia di questo MSI, con il codice dell'accesso diretto (o senza).</summary>
        public static Sede Fastmedia(string codice, bool tecnici)
        {
            return new Sede { Host = FM_HOST, Chiave = FM_CHIAVE, Api = tecnici ? FM_CONSOLE : FM_API, Codice = codice ?? "",
                              Interna = true, Testo = codice ?? "" };
        }

        /// <summary>Nome corto: solo il codice della console (24 lettere = 18 byte, riscritto torna uguale). Se no null.</summary>
        private static Sede Corto(string t)
        {
            if (t.Length != 24 || !Regex.IsMatch(t, "^[A-Za-z0-9_-]{24}\\z")) return null;
            byte[] b;
            try { b = Convert.FromBase64String(t.Replace('-', '+').Replace('_', '/')); }
            catch (FormatException) { return null; }
            if (b.Length != 18 || Convert.ToBase64String(b).Replace('+', '-').Replace('/', '_') != t) return null;
            return Fastmedia(t, false);
        }

        // Cosa puo' arrivare in --sede (FMSEDE): un token o un nome di file. Mai virgolette, separatori di percorso o
        // caratteri strani; il senso vero lo controllano DalTesto/DalNome qui sotto.
        public static readonly Regex FORMATO = new Regex(@"^[A-Za-z0-9 ._()\-]{0,400}\z");

        /// <summary>Il testo dopo «-licensed-»; "" se nel nome non c'e' (file rinominato o pacchetto generico).</summary>
        public static bool NomeConSede(string percorso)
        {
            return (percorso ?? "").IndexOf("-licensed-", StringComparison.OrdinalIgnoreCase) >= 0;
        }

        public static Sede DalNome(string percorso)
        {
            var nome = percorso ?? "";
            var i = nome.LastIndexOf("-licensed-", StringComparison.OrdinalIgnoreCase);
            if (i < 0) return null;
            // si ferma al primo carattere che non puo' esserci: «.msi», « (1).msi», «(1).msi», « - Copia.msi»
            return DalTesto(Regex.Match(nome.Substring(i + 10), "^[A-Za-z0-9_-]*").Value);
        }

        public static Sede DalTesto(string t)
        {
            t = t ?? "";
            if (t.Length > 400 || !Regex.IsMatch(t, "^[A-Za-z0-9_-]+\\z")) return null;
            var s = Leggi(t) ?? Corto(t);
            if (s != null) return s;
            // alcuni browser rinominano in «nome-1.msi» o «nome_1.msi»: il controllo in fondo (o i 24 caratteri del codice)
            // dice qual e' quello giusto
            var m = Regex.Match(t, "^(.+?)[-_][0-9]{1,3}\\z");
            return m.Success ? Leggi(m.Groups[1].Value) ?? Corto(m.Groups[1].Value) : null;
        }

        private static Sede Leggi(string t)
        {
            byte[] b;
            try { b = Convert.FromBase64String(t.Replace('-', '+').Replace('_', '/') + new string('=', (4 - t.Length % 4) % 4)); }
            catch (FormatException) { return null; }
            if (b.Length < 8) return null;
            var corpo = b.Take(b.Length - 4).ToArray();
            using (var h = SHA256.Create())
                if (!h.ComputeHash(corpo).Take(4).SequenceEqual(b.Skip(b.Length - 4))) return null;
            if ((corpo[0] & 15) != VERSIONE) return null;
            var s = new Sede { Testo = t, Interna = (corpo[0] & F_INTERNA) != 0 };
            var p = 1;
            try
            {
                s.Chiave = (corpo[0] & F_CHIAVE32) != 0 ? Convert.ToBase64String(Pezzo(corpo, ref p, 32)) : Stringa(corpo, ref p);
                s.Host = Stringa(corpo, ref p);
                s.Api = (corpo[0] & F_API_HOST) != 0 ? "https://" + s.Host : Stringa(corpo, ref p);
                s.Codice = (corpo[0] & F_CODICE18) != 0
                    ? Convert.ToBase64String(Pezzo(corpo, ref p, 18)).Replace('+', '-').Replace('/', '_') : Stringa(corpo, ref p);
            }
            catch (InvalidDataException) { return null; }
            if (p != corpo.Length) return null;
            return Regex.IsMatch(s.Host, "^[A-Za-z0-9.-]{1,100}\\z") && Regex.IsMatch(s.Chiave, "^[A-Za-z0-9+/=_-]{20,100}\\z")
                && Regex.IsMatch(s.Api, "^(https?://[A-Za-z0-9.-]+(:[0-9]{1,5})?/?)?\\z")
                && Regex.IsMatch(s.Codice, "^([A-Za-z0-9_-]{16,64})?\\z") ? s : null;
        }

        private static byte[] Pezzo(byte[] b, ref int p, int n)
        {
            if (p + n > b.Length) throw new InvalidDataException();
            var r = b.Skip(p).Take(n).ToArray(); p += n; return r;
        }

        private static string Stringa(byte[] b, ref int p)
        {
            var n = Pezzo(b, ref p, 1)[0];
            return Encoding.ASCII.GetString(Pezzo(b, ref p, n));
        }

        /// <summary>Stringa per «rustdesk.exe --config»: JSON, base64 da indirizzi, al contrario (come config_string della console).</summary>
        public string Config()
        {
            var j = "{\"host\":\"" + Host + "\",\"relay\":\"" + Host + "\",\"api\":\"" + Api + "\",\"key\":\"" + Chiave + "\"}";
            var c = Convert.ToBase64String(Encoding.ASCII.GetBytes(j)).Replace('+', '-').Replace('/', '_').ToCharArray();
            Array.Reverse(c);
            return new string(c);
        }
    }
}
