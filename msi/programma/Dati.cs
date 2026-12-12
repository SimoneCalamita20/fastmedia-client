// Dati del PC per la scheda in console: gli stessi del comando dell'accesso diretto (INFO_PS in accesso_diretto.py).
// Sola lettura: hardware, sistema, licenze, dischi, antivirus; niente file personali.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Management;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using Microsoft.Win32;

namespace Fastmedia
{
    internal static class Dati
    {
        private static List<ManagementBaseObject> Wmi(string domanda, string spazio = @"root\cimv2")
        {
            using (var q = new ManagementObjectSearcher(spazio, domanda)) return q.Get().Cast<ManagementBaseObject>().ToList();
        }

        private static string S(ManagementBaseObject o, string campo) { return Convert.ToString(o[campo] ?? "").Trim(); }

        private static string Reg(string chiave, string valore)
        {
            using (var b = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Registry64))
            using (var k = b.OpenSubKey(chiave)) return k == null ? "" : Convert.ToString(k.GetValue(valore) ?? "");
        }

        public static Dictionary<string, string> Raccogli()
        {
            var d = new Dictionary<string, string>();
            Action<Action> prova = a => { try { a(); } catch (Exception) { } };   // un dato che manca non ferma gli altri
            prova(() =>
            {
                var c = Wmi("SELECT * FROM Win32_ComputerSystem").First();
                d["produttore"] = S(c, "Manufacturer"); d["modello"] = S(c, "Model"); d["dominio"] = S(c, "Domain");
                d["ram"] = Math.Round(Convert.ToDouble(c["TotalPhysicalMemory"]) / (1 << 30), 1).ToString(System.Globalization.CultureInfo.InvariantCulture) + " GB";
            });
            prova(() => d["seriale"] = S(Wmi("SELECT SerialNumber FROM Win32_BIOS").First(), "SerialNumber"));
            prova(() =>
            {
                var o = Wmi("SELECT * FROM Win32_OperatingSystem").First();
                d["sistema"] = S(o, "Caption"); d["versione"] = S(o, "Version") + " build " + S(o, "BuildNumber");
                d["installato"] = ManagementDateTimeConverter.ToDateTime(S(o, "InstallDate")).ToString("dd'/'MM'/'yyyy");
                d["avvio"] = ManagementDateTimeConverter.ToDateTime(S(o, "LastBootUpTime")).ToString("dd'/'MM'/'yyyy HH':'mm");
            });
            prova(() =>
            {
                var v = Reg(@"SOFTWARE\Microsoft\Windows NT\CurrentVersion", "DisplayVersion");
                if (v != "") d["versione"] = v + " (" + (d.ContainsKey("versione") ? d["versione"] : "") + ")";
            });
            prova(() => d["cpu"] = S(Wmi("SELECT Name FROM Win32_Processor").First(), "Name"));
            prova(() => d["dischi"] = string.Join("; ", Wmi("SELECT DeviceID, FreeSpace, Size FROM Win32_LogicalDisk WHERE DriveType=3").Select(x =>
                S(x, "DeviceID") + " " + Math.Round(Convert.ToDouble(x["FreeSpace"]) / (1 << 30)) + " GB liberi su " + Math.Round(Convert.ToDouble(x["Size"]) / (1 << 30)) + " GB")));
            string[] stato = { "non attivato", "attivato", "periodo di prova", "periodo di tolleranza", "non originale", "da attivare", "tolleranza estesa" };
            prova(() =>
            {
                var l = Wmi("SELECT ApplicationID, LicenseStatus, Description, Name, PartialProductKey FROM SoftwareLicensingProduct WHERE PartialProductKey IS NOT NULL");
                var w = l.FirstOrDefault(x => S(x, "ApplicationID") == "55c92734-d682-4d71-983e-d6ec3f16059f");
                if (w != null) d["licenza_windows"] = stato[Convert.ToInt32(w["LicenseStatus"])] + " · " + S(w, "Description").Split(',').Skip(1).FirstOrDefault() + " · chiave …" + S(w, "PartialProductKey");
                var o = l.Where(x => S(x, "ApplicationID") == "0ff1ce15-a989-479d-af46-f275c6370663").Select(x =>
                    S(x, "Name").Split(',')[0] + ": " + stato[Convert.ToInt32(x["LicenseStatus"])] + " · chiave …" + S(x, "PartialProductKey")).ToList();
                if (o.Count > 0) d["licenza_office"] = string.Join("; ", o);
            });
            prova(() =>
            {
                const string k = @"SOFTWARE\Microsoft\Office\ClickToRun\Configuration";
                var o = (Reg(k, "ProductReleaseIds") + " " + Reg(k, "VersionToReport")).Trim();
                if (o != "") d["office"] = o;
            });
            prova(() =>
            {
                var a = Wmi("SELECT displayName FROM AntiVirusProduct", @"root\SecurityCenter2").Select(x => S(x, "displayName")).ToList();
                if (a.Count > 0) d["antivirus"] = string.Join(", ", a);
            });
            prova(() =>
            {
                var h = Wmi("SELECT HotFixID, InstalledOn FROM Win32_QuickFixEngineering").Select(x =>
                {
                    DateTime q;   // Windows scrive la data all'americana
                    return new { id = S(x, "HotFixID"), q = DateTime.TryParse(S(x, "InstalledOn"), System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.None, out q) ? q : DateTime.MinValue };
                }).Where(x => x.q != DateTime.MinValue).OrderByDescending(x => x.q).FirstOrDefault();
                if (h != null) d["ultimo_aggiornamento"] = h.id + " del " + h.q.ToString("dd'/'MM'/'yyyy");
            });
            prova(() => d["ip"] = string.Join(", ", NetworkInterface.GetAllNetworkInterfaces().SelectMany(n => n.GetIPProperties().UnicastAddresses)
                .Where(u => u.Address.AddressFamily == AddressFamily.InterNetwork).Select(u => u.Address.ToString())
                .Where(i => !i.StartsWith("127.") && !i.StartsWith("169.254.")).Distinct()));
            return d;
        }
    }
}
