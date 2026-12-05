namespace RemObjects.InternetPack.WebRTC;

uses RemObjects.Elements.RTL;

type
  IceDescription = public class
  public
    property Host: String;
    property Port: UInt16;
    property ReflexiveHost: String;
    property ReflexivePort: UInt16;
    property SctpPort: UInt16 := 5000;
    property Username: String;
    property Password: String;
    property Fingerprint: String;
    property Setup: String;

    class method RandomBytes(count: Integer): array of Byte;
    begin
      result := new Byte[count];
      {$IF ECHOES}
      using rng := System.Security.Cryptography.RandomNumberGenerator.Create do rng.GetBytes(result);
      {$ELSE}
      rtl.arc4random_buf(@result[0],count);
      {$ENDIF}
    end;

    class method Local(aHost: String; aPort: UInt16; aFingerprint: String; aOffer: Boolean): IceDescription;
    begin
      result := new IceDescription;
      result.Host := aHost;
      result.Port := aPort;
      result.Setup := if aOffer then 'actpass' else 'active';
      result.Username := RemObjects.Elements.RTL.Convert.ToHexString(RandomBytes(8));
      result.Password := RemObjects.Elements.RTL.Convert.ToHexString(RandomBytes(24));
      result.Fingerprint := aFingerprint;
    end;

    method Encode: String;
    begin
      var digest := '';
      for i: Integer := 0 to 31 do begin
        if i > 0 then digest := digest+':';
        digest := digest+Fingerprint.Substring(i*2,2);
      end;
      var crlf := #13#10;
      result := 'v=0'+crlf+'o=- 1 1 IN IP4 '+Host+crlf+'s=-'+crlf+'t=0 0'+crlf+
        'a=group:BUNDLE data'+crlf+'m=application 9 UDP/DTLS/SCTP webrtc-datachannel'+crlf+
        'c=IN IP4 0.0.0.0'+crlf+'a=mid:data'+crlf+'a=ice-ufrag:'+Username+crlf+'a=ice-pwd:'+Password+crlf+
        'a=fingerprint:sha-256 '+digest+crlf+'a=setup:'+Setup+crlf+'a=sctp-port:'+RemObjects.Elements.RTL.Convert.ToString(Int32(SctpPort))+crlf+
        'a=max-message-size:65536'+crlf+'a=candidate:1 1 UDP 2130706431 '+Host+' '+RemObjects.Elements.RTL.Convert.ToString(Int32(Port))+' typ host'+crlf;
      if assigned(ReflexiveHost) then
        result := result+'a=candidate:2 1 UDP 1694498815 '+ReflexiveHost+' '+RemObjects.Elements.RTL.Convert.ToString(Int32(ReflexivePort))+
          ' typ srflx raddr '+Host+' rport '+RemObjects.Elements.RTL.Convert.ToString(Int32(Port))+crlf;
      result := result+'a=end-of-candidates'+crlf;
    end;

    class method Decode(s: String; aOffer: Boolean): IceDescription;
    begin
      if (length(s) > 48000) or s.Contains(#0) then raise new Exception('Invalid WebRTC SDP.');
      result := new IceDescription;
      var media := false;
      var sctp := false;
      for each raw in s.Split(#10,false) do begin
        var line := raw.Trim;
        if line.StartsWith('m=') then begin
          if media or not line.StartsWith('m=application ') or not line.EndsWith(' UDP/DTLS/SCTP webrtc-datachannel') then raise new Exception('Unsupported SDP media section.');
          media := true;
        end
        else if line.StartsWith('a=ice-ufrag:') then result.Username := line.Substring(12)
        else if line.StartsWith('a=ice-pwd:') then result.Password := line.Substring(10)
        else if line.StartsWith('a=fingerprint:sha-256 ') then begin
          var encoded := line.Substring(22);
          var parts := encoded.Split(':',false);
          if parts.Count <> 32 then raise new Exception('Invalid DTLS fingerprint.');
          var value := '';
          for each part in parts do begin
            if (length(part) <> 2) or not assigned(RemObjects.Elements.RTL.Convert.TryHexStringToUInt32(part)) then raise new Exception('Invalid DTLS fingerprint.');
            value := value+part.ToUpperInvariant;
          end;
          result.Fingerprint := value;
        end
        else if line.StartsWith('a=setup:') then result.Setup := line.Substring(8)
        else if line.StartsWith('a=sctp-port:') then begin
          var portNumber := RemObjects.Elements.RTL.Convert.TryToInt32(line.Substring(12));
          if not assigned(portNumber) or (portNumber < 1) or (portNumber > 65535) then raise new Exception('Invalid SDP SCTP port.');
          result.SctpPort := UInt16(portNumber);
          sctp := true;
        end
        else if line.StartsWith('a=candidate:') then begin
          var parts := line.Split(' ',true);
          if (parts.Count >= 8) and (parts[1] = '1') and (parts[2].ToUpperInvariant = 'UDP') and
             (parts[6] = 'typ') and ((parts[7] = 'host') or (parts[7] = 'srflx')) and not parts[4].Contains(':') then begin
            var portNumber := RemObjects.Elements.RTL.Convert.TryToInt32(parts[5]);
            if assigned(portNumber) and (portNumber > 0) and (portNumber <= 65535) then begin
              if (parts[7] = 'host') and not assigned(result.Host) then begin
                result.Port := UInt16(portNumber);
                result.Host := parts[4];
              end
              else if (parts[7] = 'srflx') and not assigned(result.ReflexiveHost) then begin
                result.ReflexivePort := UInt16(portNumber);
                result.ReflexiveHost := parts[4];
              end;
            end;
          end;
        end;
      end;
      if not media or not sctp or not assigned(result.Host) or not assigned(result.Fingerprint) or
         (length(result.Username) < 4) or (length(result.Username) > 256) or
         (length(result.Password) < 22) or (length(result.Password) > 256) or
         (aOffer and (result.Setup <> 'actpass')) or (not aOffer and (result.Setup <> 'active')) then
        raise new Exception('Incomplete or incompatible WebRTC host description.');
    end;
  end;
end.
