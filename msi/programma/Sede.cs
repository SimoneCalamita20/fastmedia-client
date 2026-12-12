// La sede a cui collegare il PC, letta dal nome del file .msi:
//   Fastmedia-Assistenza-<sede>-licensed-<testo>.msi
// <testo> e' base64 «da indirizzi» (senza =) di: segni (1 byte), chiave, indirizzo, api, codice, controllo (4 byte).
// Il nome lo scrive la console (master/app/msi_unico.py). E' un dato non fidato: si accettano solo lettere e lunghezze
// previste. L'indirizzo della console NON e' nel nome: e' fisso qui (Console.Indirizzo).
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
            var s = Leggi(t);
            if (s != null) return s;
            // alcuni browser rinominano in «nome-1.msi» o «nome_1.msi»: il controllo in fondo dice qual e' quello giusto
            var m = Regex.Match(t, "^(.+?)[-_][0-9]{1,3}\\z");
            return m.Success ? Leggi(m.Groups[1].Value) : null;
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
