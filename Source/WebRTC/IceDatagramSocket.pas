namespace RemObjects.InternetPack.WebRTC;

uses RemObjects.Elements.RTL;

{$IF TOFFEE}
type
  InterfaceEntry = record
    Next: ^InterfaceEntry;
    Name: ^AnsiChar;
    Flags: UInt32;
    Address: ^rtl.__struct_sockaddr;
    Netmask, Destination, Data: ^Void;
  end;
[System.Runtime.InteropServices.DllImport('/usr/lib/libSystem.B.dylib')]
method getifaddrs(var entries: ^InterfaceEntry): Int32; external;
[System.Runtime.InteropServices.DllImport('/usr/lib/libSystem.B.dylib')]
method freeifaddrs(entries: ^InterfaceEntry); external;
{$ENDIF}

type
  // A bound UDP socket shared by ICE consent checks and DTLS records.
  IceDatagramSocket = public class
  private
    fSendError: Int32;
    fBuffer := new Byte[65535];
    {$IF ECHOES}
    fSocket: System.Net.Sockets.Socket;
    {$ELSE}
    fHandle: Int32 := -1;

    class method SwapPort(a: UInt16): UInt16;
    begin
      result := UInt16(((a and $ff) shl 8) or (a shr 8));
    end;

    class method Address(aHost: String; aPort: UInt16): rtl.__struct_sockaddr_in;
    begin
      result := default(rtl.__struct_sockaddr_in);
      result.sin_len := sizeOf(rtl.__struct_sockaddr_in);
      result.sin_family := rtl.AF_INET;
      result.sin_port := SwapPort(aPort);
      var text := RemObjects.Elements.RTL.Convert.ToUtf8Bytes(aHost+#0);
      if rtl.inet_pton(rtl.AF_INET,^AnsiChar(@text[0]),@result.sin_addr) <> 1 then
        raise new Exception('Expected a numeric IPv4 host candidate.');
    end;
    {$ENDIF}
  public
    // Candidate hints only. A tunnel address is never proof of a paired identity.
    class method StreamRoute(aHost: String; aTunnel: Boolean): nullable String;
    begin
      var parts := aHost.Split('.',false);
      if parts.Count <> 4 then exit nil;
      var octets := new Int32[4];
      for i: Integer := 0 to 3 do begin
        var value := RemObjects.Elements.RTL.Convert.TryToInt32(parts[i]);
        if not assigned(value) or (value < 0) or (value > 255) then exit nil;
        octets[i] := value;
        if parts[i] <> RemObjects.Elements.RTL.Convert.ToString(octets[i]) then exit nil;
      end;
      if aTunnel then begin
        if (octets[0] = 100) and (octets[1] >= 64) and (octets[1] <= 127) then exit 'Tailscale';
        exit nil;
      end;
      if (octets[0] = 10) or ((octets[0] = 192) and (octets[1] = 168)) or
         ((octets[0] = 172) and (octets[1] >= 16) and (octets[1] <= 31)) then exit 'LAN';
      exit nil;
    end;

    class method StreamAddresses(aTunnel: Boolean): List<String>;
    begin
      result := new List<String>;
      {$IF TOFFEE}
      var entries: ^InterfaceEntry := nil;
      if getifaddrs(var entries) = 0 then try
        var entry := entries;
        while entry <> nil do begin
          var current := entry;
          entry := entry^.Next;
          if (current^.Address = nil) or (current^.Address^.sa_family <> rtl.AF_INET) or
             ((current^.Flags and 1) = 0) or (current^.Name = nil) then continue;
          var iface := Foundation.NSString.stringWithUTF8String(current^.Name);
          if aTunnel then begin
            if not iface.hasPrefix('utun') then continue;
          end else if not iface.hasPrefix('en') then continue;
          var addr := ^rtl.__struct_sockaddr_in(current^.Address);
          var text := new Byte[16];
          if rtl.inet_ntop(rtl.AF_INET,@addr^.sin_addr,^AnsiChar(@text[0]),16) = nil then continue;
          var count := 0;
          while text[count] <> 0 do inc(count);
          var host := RemObjects.Elements.RTL.Convert.Utf8BytesToString(text,count);
          if assigned(StreamRoute(host,aTunnel)) and not result.Contains(host) then result.Add(host);
        end;
      finally
        freeifaddrs(entries);
      end;
      {$ELSE}
      for each nic in System.Net.NetworkInformation.NetworkInterface.GetAllNetworkInterfaces do begin
        if nic.OperationalStatus <> System.Net.NetworkInformation.OperationalStatus.Up then continue;
        var tunnel := nic.Name.ToLowerInvariant.StartsWith('tailscale') or nic.Description.ToLowerInvariant.Contains('tailscale');
        if tunnel <> aTunnel then continue;
        if not tunnel and not (nic.NetworkInterfaceType in [System.Net.NetworkInformation.NetworkInterfaceType.Wireless80211,System.Net.NetworkInformation.NetworkInterfaceType.Ethernet]) then continue;
        for each info in nic.GetIPProperties.UnicastAddresses do begin
          if info.Address.AddressFamily <> System.Net.Sockets.AddressFamily.InterNetwork then continue;
          var host := info.Address.ToString;
          if assigned(StreamRoute(host,tunnel)) and not result.Contains(host) then result.Add(host);
        end;
      end;
      {$ENDIF}
    end;

    class method LocalAddress: String;
    begin
      {$IF TOFFEE}
      var rank := 0;
      var entries: ^InterfaceEntry := nil;
      if getifaddrs(var entries) = 0 then try
        var entry := entries;
        while entry <> nil do begin
          if (entry^.Address <> nil) and (entry^.Address^.sa_family = rtl.AF_INET) and
             ((entry^.Flags and 1) <> 0) and (entry^.Name <> nil) then begin
            var iface := Foundation.NSString.stringWithUTF8String(entry^.Name);
            var priority := 0;
            if iface.isEqualToString('en0') then priority := 4
            else if iface.isEqualToString('pdp_ip0') then priority := 3
            else if iface.hasPrefix('pdp_ip') then priority := 2
            else if iface.hasPrefix('en') then priority := 1;
            if priority <= rank then begin entry := entry^.Next; continue; end;
            var addr := ^rtl.__struct_sockaddr_in(entry^.Address);
            var text := new Byte[16];
            if rtl.inet_ntop(rtl.AF_INET,@addr^.sin_addr,^AnsiChar(@text[0]),16) <> nil then begin
              var count := 0;
              while text[count] <> 0 do inc(count);
              result := RemObjects.Elements.RTL.Convert.Utf8BytesToString(text,count);
              rank := priority;
            end;
          end;
          entry := entry^.Next;
        end;
      finally
        freeifaddrs(entries);
      end;
      if assigned(result) then exit;
      {$ELSE}
      for each nic in System.Net.NetworkInformation.NetworkInterface.GetAllNetworkInterfaces do
        if (nic.OperationalStatus = System.Net.NetworkInformation.OperationalStatus.Up) and
           (nic.NetworkInterfaceType in [System.Net.NetworkInformation.NetworkInterfaceType.Wireless80211,System.Net.NetworkInformation.NetworkInterfaceType.Ethernet,System.Net.NetworkInformation.NetworkInterfaceType.Wwanpp,System.Net.NetworkInformation.NetworkInterfaceType.Wwanpp2]) then
          for each info in nic.GetIPProperties.UnicastAddresses do
            if info.Address.AddressFamily = System.Net.Sockets.AddressFamily.InterNetwork then exit info.Address.ToString;
      {$ENDIF}
      raise new Exception('No active Wi-Fi, Ethernet or cellular IPv4 address is available.');
    end;

    property LastSendError: Int32 read fSendError;
    property Port: UInt16; readonly;
    constructor(aBindAddress: String; aPort: UInt16 := 0);
    begin
      {$IF ECHOES}
      fSocket := new System.Net.Sockets.Socket(System.Net.Sockets.AddressFamily.InterNetwork,System.Net.Sockets.SocketType.Dgram,System.Net.Sockets.ProtocolType.Udp);
      try
        // ICE probes several destinations on one socket. On Windows an ICMP port
        // unreachable for one candidate must not abort receives from the others.
        if System.Environment.OSVersion.Platform = System.PlatformID.Win32NT then
          fSocket.IOControl(System.Net.Sockets.IOControlCode($9800000C), new Byte[4], nil); // SIO_UDP_CONNRESET
        fSocket.Bind(new System.Net.IPEndPoint(System.Net.IPAddress.Parse(aBindAddress),aPort));
        fSocket.Blocking := false;
        Port := UInt16((fSocket.LocalEndPoint as System.Net.IPEndPoint).Port);
      except
        Close;
        raise;
      end;
      {$ELSE}
      var address := Address(aBindAddress,aPort);
      fHandle := rtl.socket(rtl.AF_INET,rtl.SOCK_DGRAM,rtl.IPPROTO_UDP);
      if fHandle < 0 then raise new Exception('Could not allocate UDP socket.');
      try
        var size := rtl.socklen_t(sizeOf(rtl.__struct_sockaddr_in));
        if (rtl.bind(fHandle,^rtl.__struct_sockaddr(@address),size) <> 0) or
           (rtl.getsockname(fHandle,^rtl.__struct_sockaddr(@address),@size) <> 0) then
          raise new Exception('Could not bind ICE UDP socket.');
        Port := SwapPort(address.sin_port);
      except
        Close;
        raise;
      end;
      {$ENDIF}
    end;

    method Close;
    begin
      {$IF ECHOES}
      fSocket:Dispose;
      fSocket := nil;
      {$ELSE}
      if fHandle >= 0 then begin
        rtl.close(fHandle);
        fHandle := -1;
      end;
      {$ENDIF}
    end;

    method Send(aPacket: array of Byte; aHost: String; aPort: UInt16);
    begin
      if (length(aPacket) = 0) or (length(aPacket) > 65507) then raise new Exception('Invalid UDP payload.');
      {$IF ECHOES}
      var count: Int32;
      try
        count := fSocket.SendTo(aPacket,new System.Net.IPEndPoint(System.Net.IPAddress.Parse(aHost),aPort));
      except
        on e: System.Net.Sockets.SocketException do begin
          fSendError := e.ErrorCode;
          case e.SocketErrorCode of
            System.Net.Sockets.SocketError.NetworkUnreachable,
            System.Net.Sockets.SocketError.HostUnreachable,
            System.Net.Sockets.SocketError.WouldBlock,
            System.Net.Sockets.SocketError.NoBufferSpaceAvailable: exit;
          end;
          raise;
        end;
      end;
      {$ELSE}
      var remote := Address(aHost,aPort);
      var count := rtl.sendto(fHandle,@aPacket[0],length(aPacket),rtl.MSG_DONTWAIT,^rtl.__struct_sockaddr(@remote),sizeOf(rtl.__struct_sockaddr_in));
      if count < 0 then begin
        fSendError := rtl.__error^;
        // The first send may race the iOS Local Network permission sheet.
        if LastSendError in [rtl.EINTR,rtl.EAGAIN,rtl.ENOBUFS,rtl.EHOSTUNREACH,rtl.ENETUNREACH,rtl.EHOSTDOWN,rtl.EACCES,rtl.EPERM] then exit;
        raise new Exception('UDP send failed (errno '+RemObjects.Elements.RTL.Convert.ToString(LastSendError)+').');
      end;
      {$ENDIF}
      fSendError := 0;
      if count <> length(aPacket) then raise new Exception('Could not send ICE datagram.');
    end;

    method Receive(out aHost: String; out aPort: UInt16): nullable array of Byte;
    begin
      aHost := nil;
      aPort := 0;
      {$IF ECHOES}
      if not fSocket.Poll(0,System.Net.Sockets.SelectMode.SelectRead) then exit nil;
      var source: System.Net.EndPoint := new System.Net.IPEndPoint(System.Net.IPAddress.Any,0);
      var buffer := fBuffer;
      var count := fSocket.ReceiveFrom(buffer,var source);
      aHost := (source as System.Net.IPEndPoint).Address.ToString;
      aPort := UInt16((source as System.Net.IPEndPoint).Port);
      {$ELSE}
      var source := default(rtl.__struct_sockaddr_in);
      var size := rtl.socklen_t(sizeOf(rtl.__struct_sockaddr_in));
      var buffer := fBuffer;
      var count := rtl.recvfrom(fHandle,@buffer[0],length(buffer),rtl.MSG_DONTWAIT,^rtl.__struct_sockaddr(@source),@size);
      if count < 0 then begin
        if (rtl.__error^ = rtl.EAGAIN) or (rtl.__error^ = rtl.EINTR) then exit nil;
        raise new Exception('Could not receive ICE datagram.');
      end;
      var text := new Byte[16];
      if rtl.inet_ntop(rtl.AF_INET,@source.sin_addr,^AnsiChar(@text[0]),16) = nil then raise new Exception('Invalid UDP source address.');
      var chars := 0;
      while (chars < 16) and (text[chars] <> 0) do inc(chars);
      aHost := RemObjects.Elements.RTL.Convert.Utf8BytesToString(text,chars);
      aPort := SwapPort(source.sin_port);
      {$ENDIF}
      result := new Byte[count];
      for i: Integer := 0 to count-1 do result[i] := buffer[i];
    end;
  end;
end.
