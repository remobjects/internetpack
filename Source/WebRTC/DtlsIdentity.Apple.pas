namespace RemObjects.InternetPack.WebRTC;

uses Foundation, Security, CoreFoundation, RemObjects.Elements.RTL;

type
  // DTLS identities are ephemeral. Authentication is by the fingerprint in
  // the signed SDP, independently of the installation key used for pairing.
  DtlsIdentity = public class
  private
    fIdentity: SecIdentityRef;

    class method Join(a,b: array of Byte): array of Byte;
    begin
      result := new Byte[length(a)+length(b)];
      for i: Integer := 0 to length(a)-1 do result[i] := a[i];
      for i: Integer := 0 to length(b)-1 do result[length(a)+i] := b[i];
    end;

    class method Der(tag: Byte; data: array of Byte): array of Byte;
    begin
      var size := length(data);
      var header: array of Byte;
      if size < 128 then header := [tag,Byte(size)]
      else if size < 256 then header := [tag,$81,Byte(size)]
      else if size < 65536 then header := [tag,$82,Byte(size shr 8),Byte(size and $ff)]
      else raise new Exception('DTLS certificate field is too large.');
      result := Join(header,data);
    end;

    class method Bytes(data: NSData): array of Byte;
    begin
      result := new Byte[data.length];
      if length(result) > 0 then data.getBytes(@result[0]) length(length(result));
    end;

    class method Certificate(key: SecKeyRef): array of Byte;
    begin
      var pub := SecKeyCopyPublicKey(key);
      if pub = nil then raise new Exception('Could not read DTLS public key.');
      var point: array of Byte;
      try
        var data := SecKeyCopyExternalRepresentation(pub,nil);
        if data = nil then raise new Exception('Could not encode DTLS public key.');
        try point := Bytes(bridge<NSData>(data)); finally CFRelease(data); end;
      finally CFRelease(pub); end;
      if (length(point) <> 65) or (point[0] <> 4) then raise new Exception('Expected uncompressed P-256 key.');

      var serial := new Byte[16];
      if SecRandomCopyBytes(kSecRandomDefault,length(serial),@serial[0]) <> errSecSuccess then raise new Exception('No random serial available.');
      serial[0] := (serial[0] and $7f) or 1;
      var sigAlg := RemObjects.Elements.RTL.Convert.HexStringToByteArray('300A06082A8648CE3D040302');
      var keyAlg := RemObjects.Elements.RTL.Convert.HexStringToByteArray('301306072A8648CE3D020106082A8648CE3D030107');
      var name := Der($30,Der($31,Der($30,Join(RemObjects.Elements.RTL.Convert.HexStringToByteArray('0603550403'),
        Der($0c,RemObjects.Elements.RTL.Convert.ToUtf8Bytes('InternetPack WebRTC'))))));
      var format := new NSDateFormatter;
      format.locale := new NSLocale withLocaleIdentifier('en_US_POSIX');
      format.timeZone := NSTimeZone.timeZoneForSecondsFromGMT(0);
      format.dateFormat := "yyMMddHHmmss'Z'";
      var fromDate := format.stringFromDate(NSDate.dateWithTimeIntervalSinceNow(-300));
      var untilDate := format.stringFromDate(NSDate.dateWithTimeIntervalSinceNow(86400));
      var validity := Der($30,Join(Der($17,RemObjects.Elements.RTL.Convert.ToUtf8Bytes(fromDate)),
                                     Der($17,RemObjects.Elements.RTL.Convert.ToUtf8Bytes(untilDate))));
      var spki := Der($30,Join(keyAlg,Der(3,Join([0],point))));
      var tbs := Der($30,Join(Join(Join(Der(2,serial),sigAlg),Join(name,validity)),Join(name,spki)));
      var signature := SecKeyCreateSignature(key,kSecKeyAlgorithmECDSASignatureMessageX962SHA256,
        bridge<CFDataRef>(NSData.dataWithBytes(@tbs[0]) length(length(tbs))),nil);
      if signature = nil then raise new Exception('Could not sign DTLS identity.');
      try result := Der($30,Join(Join(tbs,sigAlg),Der(3,Join([0],Bytes(bridge<NSData>(signature))))));
      finally CFRelease(signature); end;
    end;

  public
    property Identity: SecIdentityRef read fIdentity;
    property Fingerprint: String; readonly;
    constructor;
    begin
      var options := new NSMutableDictionary;
      options[bridge<NSString>(kSecAttrKeyType)] := bridge<NSString>(kSecAttrKeyTypeECSECPrimeRandom);
      options[bridge<NSString>(kSecAttrKeySizeInBits)] := NSNumber.numberWithInteger(256);
      var key := SecKeyCreateRandomKey(bridge<CFDictionaryRef>(options),nil);
      if key = nil then raise new Exception('Could not create ephemeral DTLS key.');
      try
        var der := Certificate(key);
        var cert := SecCertificateCreateWithData(nil,bridge<CFDataRef>(NSData.dataWithBytes(@der[0]) length(length(der))));
        if cert = nil then raise new Exception('Invalid DTLS certificate.');
        try
          fIdentity := SecIdentityCreate(nil,cert,key);
          if fIdentity = nil then raise new Exception('Could not bind DTLS key and certificate.');
          var hash := new Byte[32];
          CC_SHA256(@der[0],UInt32(length(der)),@hash[0]);
          Fingerprint := RemObjects.Elements.RTL.Convert.ToHexString(hash).ToUpperInvariant;
        finally CFRelease(cert); end;
      finally CFRelease(key); end;
    end;

    method Close;
    begin
      if assigned(fIdentity) then begin CFRelease(fIdentity); fIdentity := nil; end;
    end;
  end;
end.
