function Initialize-KNATWtsApi {
    [CmdletBinding()]
    param ()

    if ('KNAT.Native.WtsApi' -as [type]) {
        return
    }

    $source = @'
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Net;
using System.Runtime.InteropServices;

namespace KNAT.Native
{
    public enum WTS_CONNECTSTATE_CLASS
    {
        Active, Connected, ConnectQuery, Shadow, Disconnected,
        Idle, Listen, Reset, Down, Init
    }

    public enum WTS_INFO_CLASS
    {
        InitialProgram = 0, ApplicationName = 1, WorkingDirectory = 2,
        OEMId = 3, SessionId = 4, UserName = 5, WinStationName = 6,
        DomainName = 7, ConnectState = 8, ClientBuildNumber = 9,
        ClientName = 10, ClientDirectory = 11, ClientProductId = 12,
        ClientHardwareId = 13, ClientAddress = 14, ClientDisplay = 15,
        ClientProtocolType = 16
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct WTS_SESSION_INFO
    {
        public Int32 SessionID;
        public IntPtr pWinStationName;
        public WTS_CONNECTSTATE_CLASS State;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct WTS_CLIENT_ADDRESS
    {
        public Int32 AddressFamily;
        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 20)]
        public byte[] Address;
    }

    public sealed class WtsSessionRecord
    {
        public Int32 SessionId { get; set; }
        public string SessionName { get; set; }
        public string State { get; set; }
        public string UserName { get; set; }
        public string DomainName { get; set; }
        public string ClientName { get; set; }
        public string ClientAddress { get; set; }
        public UInt16 ProtocolType { get; set; }
    }

    public static class WtsApi
    {
        [DllImport("Wtsapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern IntPtr WTSOpenServer(string serverName);

        [DllImport("Wtsapi32.dll")]
        private static extern void WTSCloseServer(IntPtr serverHandle);

        [DllImport("Wtsapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool WTSEnumerateSessions(
            IntPtr serverHandle, Int32 reserved, Int32 version,
            out IntPtr sessionInfo, out Int32 count);

        [DllImport("Wtsapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool WTSQuerySessionInformation(
            IntPtr serverHandle, Int32 sessionId, WTS_INFO_CLASS infoClass,
            out IntPtr buffer, out Int32 bytesReturned);

        [DllImport("Wtsapi32.dll")]
        private static extern void WTSFreeMemory(IntPtr memory);

        private static string QueryString(IntPtr server, Int32 sessionId, WTS_INFO_CLASS infoClass)
        {
            IntPtr buffer = IntPtr.Zero;
            Int32 bytes = 0;
            try
            {
                if (!WTSQuerySessionInformation(server, sessionId, infoClass, out buffer, out bytes) || buffer == IntPtr.Zero)
                    return null;
                return Marshal.PtrToStringUni(buffer);
            }
            finally
            {
                if (buffer != IntPtr.Zero) WTSFreeMemory(buffer);
            }
        }

        private static UInt16 QueryUInt16(IntPtr server, Int32 sessionId, WTS_INFO_CLASS infoClass)
        {
            IntPtr buffer = IntPtr.Zero;
            Int32 bytes = 0;
            try
            {
                if (!WTSQuerySessionInformation(server, sessionId, infoClass, out buffer, out bytes) || buffer == IntPtr.Zero || bytes < 2)
                    return 0;
                return unchecked((UInt16)Marshal.ReadInt16(buffer));
            }
            finally
            {
                if (buffer != IntPtr.Zero) WTSFreeMemory(buffer);
            }
        }

        private static string QueryAddress(IntPtr server, Int32 sessionId)
        {
            IntPtr buffer = IntPtr.Zero;
            Int32 bytes = 0;
            try
            {
                if (!WTSQuerySessionInformation(server, sessionId, WTS_INFO_CLASS.ClientAddress, out buffer, out bytes) || buffer == IntPtr.Zero)
                    return null;
                WTS_CLIENT_ADDRESS address = (WTS_CLIENT_ADDRESS)Marshal.PtrToStructure(buffer, typeof(WTS_CLIENT_ADDRESS));
                if (address.AddressFamily == 2 && address.Address != null && address.Address.Length >= 6)
                    return new IPAddress(new byte[] { address.Address[2], address.Address[3], address.Address[4], address.Address[5] }).ToString();
                return null;
            }
            finally
            {
                if (buffer != IntPtr.Zero) WTSFreeMemory(buffer);
            }
        }

        public static WtsSessionRecord[] Enumerate(string computerName, bool localComputer)
        {
            IntPtr server = IntPtr.Zero;
            bool closeServer = false;
            IntPtr buffer = IntPtr.Zero;
            Int32 count = 0;
            try
            {
                if (!localComputer)
                {
                    server = WTSOpenServer(computerName);
                    if (server == IntPtr.Zero) throw new Win32Exception(Marshal.GetLastWin32Error());
                    closeServer = true;
                }
                if (!WTSEnumerateSessions(server, 0, 1, out buffer, out count))
                    throw new Win32Exception(Marshal.GetLastWin32Error());

                List<WtsSessionRecord> records = new List<WtsSessionRecord>();
                Int32 size = Marshal.SizeOf(typeof(WTS_SESSION_INFO));
                Int64 current = buffer.ToInt64();
                for (Int32 index = 0; index < count; index++)
                {
                    WTS_SESSION_INFO item = (WTS_SESSION_INFO)Marshal.PtrToStructure(new IntPtr(current), typeof(WTS_SESSION_INFO));
                    records.Add(new WtsSessionRecord
                    {
                        SessionId = item.SessionID,
                        SessionName = item.pWinStationName == IntPtr.Zero ? null : Marshal.PtrToStringUni(item.pWinStationName),
                        State = item.State.ToString(),
                        UserName = QueryString(server, item.SessionID, WTS_INFO_CLASS.UserName),
                        DomainName = QueryString(server, item.SessionID, WTS_INFO_CLASS.DomainName),
                        ClientName = QueryString(server, item.SessionID, WTS_INFO_CLASS.ClientName),
                        ClientAddress = QueryAddress(server, item.SessionID),
                        ProtocolType = QueryUInt16(server, item.SessionID, WTS_INFO_CLASS.ClientProtocolType)
                    });
                    current += size;
                }
                return records.ToArray();
            }
            finally
            {
                if (buffer != IntPtr.Zero) WTSFreeMemory(buffer);
                if (closeServer) WTSCloseServer(server);
            }
        }
    }
}
'@

    Add-Type -TypeDefinition $source -Language CSharp -ErrorAction Stop
}
