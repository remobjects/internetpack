namespace RemObjects.InternetPack.WebRTC;

uses RemObjects.Elements.RTL;

type
  // RFC 8489 short-term credentials. The fingerprint is CRC-32, distinct
  // from the CRC-32C used by the SCTP packet carried inside DTLS.
  IceBinding = public static class
  private
    class method Read16(a: array of Byte; i: Integer): Integer;
    begin
      result := (Integer(a[i]) shl 8) or a[i+1];
    end;

    class method Put16(a: array of Byte; i, v: Integer);
    begin
      a[i] := Byte(v shr 8);
      a[i+1] := Byte(v and $ff);
    end;

    class method Put32(a: array of Byte; i: Integer; v: UInt32);
    begin
      for j: Integer := 0 to 3 do
        a[i+j] := Byte((v shr (24-j*8)) and $ff);
    end;

    class method Fingerprint(a: array of Byte; n: Integer): UInt32;
    begin
      var crc := UInt32($ffffffff);
      for i: Integer := 0 to n-1 do begin
        crc := crc xor a[i];
        for j: Integer := 0 to 7 do begin
          if (crc and 1) = 1 then crc := (crc shr 1) xor UInt32($edb88320)
          else crc := crc shr 1;
        end;
      end;
      result := (not crc) xor UInt32($5354554e);
    end;

    class method Mac(a: array of Byte; n: Integer; aPassword: String): array of Byte;
    begin
      var key := RemObjects.Elements.RTL.Convert.ToUtf8Bytes(aPassword);
      if length(key) = 0 then raise new Exception('Missing ICE credential.');
      {$IF ECHOES}
      using h := new System.Security.Cryptography.HMACSHA1(key) do
        result := h.ComputeHash(a, 0, n);
      {$ELSE}
      result := new Byte[20];
      CCHmac(kCCHmacAlgSHA1, @key[0], length(key), @a[0], n, @result[0]);
      {$ENDIF}
    end;

    class method Finish(a: array of Byte; p: Integer; aPassword: String);
    begin
      Put16(a,2,p+24-20);
      var digest := Mac(a,p,aPassword);
      Put16(a,p,8);
      Put16(a,p+2,20);
      for i: Integer := 0 to 19 do a[p+4+i] := digest[i];
      inc(p,24);
      Put16(a,2,length(a)-20);
      Put16(a,p,$8028);
      Put16(a,p+2,4);
      Put32(a,p+4,Fingerprint(a,p));
    end;

    class method Init(aType, aLength: Integer; aTransaction: array of Byte): array of Byte;
    begin
      if length(aTransaction) <> 12 then raise new Exception('Expected a 96-bit STUN transaction ID.');
      result := new Byte[aLength];
      Put16(result,0,aType);
      Put32(result,4,$2112a442);
      for i: Integer := 0 to 11 do result[8+i] := aTransaction[i];
    end;

  public
    class method Discovery(aTransaction: array of Byte): array of Byte;
    begin
      result := Init(1,20,aTransaction);
    end;

    // Stateless discovery on the public listener. Reply only to the UDP
    // source. ICE credentials and relay operations belong to other services.
    class method DiscoveryReply(request,source: array of Byte; sourcePort: UInt16): nullable array of Byte;
    begin
      if (length(request) < 20) or (length(request) > 576) or (length(source) <> 4) or (sourcePort = 0) then exit nil;
      if (Read16(request,0) <> 1) or (Read16(request,2) <> length(request)-20) or
         (Read16(request,4) <> $2112) or (Read16(request,6) <> $a442) then exit nil;
      var pos := 20;
      var fingerprinted := false;
      while pos < length(request) do begin
        if pos+4 > length(request) then exit nil;
        var kind := Read16(request,pos);
        var size := Read16(request,pos+2);
        var next := pos+4+((size+3) and not 3);
        if (next > length(request)) or (kind < $8000) then exit nil;
        if kind = $8028 then begin
          if (size <> 4) or (next <> length(request)) then exit nil;
          var fp := Fingerprint(request,pos);
          if (Read16(request,pos+4) <> Integer(fp shr 16)) or (Read16(request,pos+6) <> Integer(fp and $ffff)) then exit nil;
          fingerprinted := true;
        end;
        pos := next;
      end;
      var transaction := new Byte[12];
      for i: Integer := 0 to 11 do transaction[i] := request[8+i];
      result := Init($101,if fingerprinted then 40 else 32,transaction);
      Put16(result,2,length(result)-20);
      Put16(result,20,$20);
      Put16(result,22,8);
      result[25] := 1;
      Put16(result,26,sourcePort xor $2112);
      for i: Integer := 0 to 3 do result[28+i] := source[i] xor result[4+i];
      if fingerprinted then begin
        Put16(result,32,$8028);
        Put16(result,34,4);
        Put32(result,36,Fingerprint(result,32));
      end;
    end;

    class method MappedAddress(a,transaction: array of Byte; out host: String; out port: UInt16): Boolean;
    begin
      host := nil;
      port := 0;
      if (length(transaction) <> 12) or (length(a) < 32) or (Read16(a,0) <> $101) or
         (Read16(a,2) <> length(a)-20) or (Read16(a,4) <> $2112) or (Read16(a,6) <> $a442) then exit false;
      for i: Integer := 0 to 11 do if a[8+i] <> transaction[i] then exit false;
      var pos := 20;
      while pos+4 <= length(a) do begin
        var size := Read16(a,pos+2);
        var next := pos+4+((size+3) and not 3);
        if next > length(a) then exit false;
        if Read16(a,pos) = $20 then begin
          if (size <> 8) or (Read16(a,pos+4) <> 1) or assigned(host) then exit false;
          port := UInt16(Read16(a,pos+6) xor $2112);
          host := '';
          for i: Integer := 0 to 3 do begin
            if i > 0 then host := host+'.';
            host := host+RemObjects.Elements.RTL.Convert.ToString(Int32(a[pos+8+i] xor a[4+i]));
          end;
        end;
        if Read16(a,pos) = $8028 then begin
          if (size <> 4) or (next <> length(a)) then exit false;
          var fp := Fingerprint(a,pos);
          if (Read16(a,pos+4) <> Integer(fp shr 16)) or (Read16(a,pos+6) <> Integer(fp and $ffff)) then exit false;
        end;
        pos := next;
      end;
      result := (pos = length(a)) and assigned(host) and (port <> 0);
    end;

    class method Request(aTransaction: array of Byte; aUsername, aPassword: String; aPriority: UInt32; aTieBreaker: UInt64; aControlling, aNominate: Boolean): array of Byte;
    begin
      var nameBytes := RemObjects.Elements.RTL.Convert.ToUtf8Bytes(aUsername);
      if (length(nameBytes) = 0) or (length(nameBytes) > 513) or (aNominate and not aControlling) then
        raise new Exception('Invalid ICE connectivity check.');
      var p := 24 + ((length(nameBytes)+3) and not 3);
      var total := p + 8 + 12 + 32;
      if aNominate then inc(total,4);
      result := Init(1,total,aTransaction);
      Put16(result,20,6);
      Put16(result,22,length(nameBytes));
      for i: Integer := 0 to length(nameBytes)-1 do result[24+i] := nameBytes[i];
      Put16(result,p,$24);
      Put16(result,p+2,4);
      Put32(result,p+4,aPriority);
      inc(p,8);
      Put16(result,p,if aControlling then $802a else $8029);
      Put16(result,p+2,8);
      for i: Integer := 0 to 7 do result[p+4+i] := Byte((aTieBreaker shr (56-i*8)) and $ff);
      inc(p,12);
      if aNominate then begin
        Put16(result,p,$25);
        inc(p,4);
      end;
      Finish(result,p,aPassword);
    end;

    class method Success(aTransaction, aAddress: array of Byte; aPort: UInt16; aPassword: String): array of Byte;
    begin
      if (length(aAddress) <> 4) and (length(aAddress) <> 16) then
        raise new Exception('Expected an IPv4 or IPv6 address.');
      var size := length(aAddress);
      result := Init($101,28+size+32,aTransaction);
      Put16(result,20,$20);
      Put16(result,22,4+size);
      result[25] := if size = 4 then 1 else 2;
      Put16(result,26,aPort xor $2112);
      for i: Integer := 0 to size-1 do result[28+i] := aAddress[i] xor result[4+i];
      Finish(result,28+size,aPassword);
    end;

    class method Verify(a: array of Byte; aPassword: String): Boolean;
    begin
      result := false;
      if (length(a) < 52) or (length(a) > 65552) or ((length(a) and 3) <> 0) then exit;
      if ((a[0] and $c0) <> 0) or (Read16(a,2) <> length(a)-20) or
         (Read16(a,4) <> $2112) or (Read16(a,6) <> $a442) then exit;
      var p := 20;
      while p+4 <= length(a) do begin
        var attr := Read16(a,p);
        var size := Read16(a,p+2);
        if p+4+size > length(a) then exit;
        if attr = $8028 then exit;
        if attr = 8 then begin
          if (size <> 20) or (p+32 <> length(a)) or (Read16(a,p+24) <> $8028) or (Read16(a,p+26) <> 4) then exit;
          var fp := Fingerprint(a,p+24);
          if (Read16(a,p+28) <> Integer(fp shr 16)) or (Read16(a,p+30) <> Integer(fp and $ffff)) then exit;
          var prefix := new Byte[p];
          for i: Integer := 0 to p-1 do prefix[i] := a[i];
          Put16(prefix,2,p+24-20);
          var digest := Mac(prefix,p,aPassword);
          var diff := 0;
          for i: Integer := 0 to 19 do diff := diff or (digest[i] xor a[p+4+i]);
          exit diff = 0;
        end;
        inc(p,4+((size+3) and not 3));
      end;
    end;
  end;
end.
