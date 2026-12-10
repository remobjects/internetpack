namespace InternetPackTests;

uses
  RemObjects.Elements.EUnit,
  RemObjects.InternetPack.Http;

type
  Program = public static class
  public
    method Main: Integer;
    begin
      var lResult := Runner.RunTests(Discovery.DiscoverTests) withListener(Runner.DefaultListener);
      exit if lResult.State = TestState.Succeeded then 0 else 1;
    end;
  end;

  HttpParserTests = public class(Test)
  private
    const CRLF = #13#10;
    const RequestLine = 'POST / HTTP/1.1'+CRLF;
    const BasicFields = 'Host: localhost'+CRLF+'Connection: close'+CRLF;

    method CheckRequest(aRequest: String; aStatus: Integer; aBodyLimit: Integer := 4);
    begin
      var lServer := new HttpServer(Port := 0, BindV6 := false, MaxRequestBodyBytes := aBodyLimit);
      lServer.BindingV4.Address := System.Net.IPAddress.Loopback;
      lServer.HttpRequest += (sender, args) -> begin
        args.Response.ContentString := 'accepted';
      end;
      lServer.Open;
      try
        using lClient := new System.Net.Sockets.TcpClient do begin
          lClient.ReceiveTimeout := 5000;
          lClient.SendTimeout := 5000;
          lClient.Connect(System.Net.IPAddress.Loopback, lServer.Port);
          var lStream := lClient.GetStream;
          var lBytes := System.Text.Encoding.ASCII.GetBytes(aRequest);
          lStream.Write(lBytes, 0, lBytes.Length);
          using lReader := new System.IO.StreamReader(lStream) do begin
            var lStatus := lReader.ReadLine;
            Check.IsTrue(assigned(lStatus) and lStatus.StartsWith('HTTP/1.1 '+aStatus.ToString+' '), lStatus);
          end;
        end;
      finally
        lServer.Close;
      end;
    end;

  public
    method DeclaredBodyLimit;
    begin
      CheckRequest(RequestLine+BasicFields+'Content-Length: 0'+CRLF+CRLF, 200, 0);
      CheckRequest(RequestLine+BasicFields+'Content-Length: 1'+CRLF+CRLF, 413, 0);
      CheckRequest(RequestLine+BasicFields+'Content-Length: 4'+CRLF+CRLF+'data', 200);
      CheckRequest(RequestLine+BasicFields+'Content-Length: 5'+CRLF+CRLF, 413);
      CheckRequest(RequestLine+BasicFields+'Content-Length: 5'+CRLF+CRLF+'12345', 200, 5);
    end;

    method ChunkedBodyLimit;
    begin
      var lPrefix := RequestLine+BasicFields+'Transfer-Encoding: chunked'+CRLF+CRLF+'2'+CRLF+'ab'+CRLF;
      CheckRequest(lPrefix+'2'+CRLF+'cd'+CRLF+'0'+CRLF+CRLF, 200);
      CheckRequest(lPrefix+'3'+CRLF, 413);
    end;

    method PhysicalHeaderLines;
    begin
      var lHeaders := new System.Text.StringBuilder(RequestLine+BasicFields);
      for i: Integer := 1 to 97 do
        lHeaders.Append('X-Test: a'+CRLF);
      CheckRequest(lHeaders.ToString+CRLF, 200);
      CheckRequest(lHeaders.ToString+'X-Test: b'+CRLF+CRLF, 431);
    end;

    method AggregateHeaderBytes;
    begin
      var lHeaders := new System.Text.StringBuilder(RequestLine+BasicFields);
      while lHeaders.Length < 63000 do
        lHeaders.Append('X: '+new System.String('a', 1024)+CRLF);
      lHeaders.Append('Y: ');
      lHeaders.Append('b', 65536-lHeaders.Length-4);
      CheckRequest(lHeaders.ToString+CRLF+CRLF, 200);
      CheckRequest(lHeaders.ToString+'b'+CRLF+CRLF, 431);
    end;
  end;

end.
