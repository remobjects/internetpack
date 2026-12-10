// Regression guard: abrupt native WebSocket failures must unwind to a background caller.
namespace RemObjects.InternetPack.Tests;

uses RemObjects.InternetPack.WebSocket;

type
  Program = public static class
  private
    class method Check(aValue: Boolean; aMessage: String);
    begin
      if not aValue then
        raise new Exception(aMessage);
    end;

    {$IF ECHOES}
    class method CheckAsyncTransport(aHeaders: not nullable Dictionary<String, String>);
    begin
      // One connection waiting for its upgrade must leave another connection
      // free to exchange messages, including the message that releases the wait.
      var lClient := new WebSocketClient;
      var lUpgrade := lClient.ConnectWebSocketAsync('ws://127.0.0.1:18765/hold-upgrade', aHeaders);
      Check(not lUpgrade.IsCompleted, 'Held upgrade must stay pending');

      var lPeerUpgrade := lClient.ConnectWebSocketAsync('ws://127.0.0.1:18765/', aHeaders);
      Check(lPeerUpgrade.Wait(5000), 'Independent WebSocket connected while the first upgrade was pending');
      using lPeer := lPeerUpgrade.Result do begin
        Check(lPeer.SendTextAsync('release-upgrade').Wait(5000), 'Sent message on independent WebSocket');
        var lPeerReply := lPeer.ReadTextMessageAsync;
        Check(lPeerReply.Wait(5000), 'Received message on independent WebSocket');
        Check(lPeerReply.Result = 'release-upgrade', 'Independent WebSocket received its own echo');
      end;

      Check(lUpgrade.Wait(5000), 'Released WebSocket upgrade completed');
      using lSocket := lUpgrade.Result do begin
        // Two reads on the same connection must each receive one complete
        // message, including a UTF-8 character split across frames.
        var lFirst := lSocket.ReadTextMessageAsync;
        var lSecond := lSocket.ReadTextMessageAsync;
        Check(not lFirst.IsCompleted and not lSecond.IsCompleted, 'Reads remain pending until messages arrive');
        var lFirstSend := lSocket.SendTextAsync('é ocean');
        var lSecondSend := lSocket.SendTextAsync('second');
        Check(lFirstSend.Wait(5000) and lSecondSend.Wait(5000), 'Both sends completed');
        Check(lFirst.Wait(5000) and lSecond.Wait(5000), 'Both reads completed');
        Check((lFirst.Result = 'é ocean') and (lSecond.Result = 'second'), 'Reads received distinct complete messages in order');

        // Close must release both the read waiting for data and the next
        // read waiting for its turn on the same connection.
        var lPendingReads := [lSocket.ReadTextMessageAsync, lSocket.ReadTextMessageAsync];
        Check(not lPendingReads[0].IsCompleted and not lPendingReads[1].IsCompleted,
          'Both reads were pending before close');
        lSocket.Close;
        for each lPending in lPendingReads do begin
          var lFailure: nullable Exception := nil;
          try
            Check(lPending.Wait(5000), 'Close released the pending read');
          except
            on E: System.AggregateException do
              lFailure := E.GetBaseException;
          end;
          Check((lFailure is System.OperationCanceledException) or
                (lFailure is System.Net.WebSockets.WebSocketException) or
                (lFailure is System.ObjectDisposedException), 'Closing interrupted the pending read');
        end;
      end;
      writeLn('PASS: asynchronous upgrade, independent connection, concurrent reads and sends, and close');
    end;
    {$ENDIF}

  public
    class method Main(aArgs: array of String);
    begin
      if (length(aArgs) > 0) and (aArgs[0] = 'disconnect') then begin
        var lFinished := new &Event;
        var lFailure: Exception;
        Thread.Async(-> begin
          try
            var lHeaders := new Dictionary<String, String>;
            lHeaders['X-IP-Test'] := 'native';
            for i: Integer := 1 to 20 do begin
              var lSocket := new WebSocketClient().ConnectWebSocket('ws://127.0.0.1:18765/', lHeaders);
              var lCaught := false;
              try
                lSocket.SendText('abort');
                lSocket.ReadMessage;
              except
                on E: Exception do begin
                  lCaught := true;
                  writeLn('Caught disconnect ' + i.ToString + ': ' + E.Message);
                end;
              end;
              lSocket.Dispose;
              Check(lCaught, 'Abrupt disconnect must report failure');
            end;
            var lCaught := false;
            try
              raise new WebSocketException('direct exception probe');
            except
              on E: Exception do begin
                lCaught := true;
                writeLn('Caught direct exception: ' + E.Message);
              end;
            end;
            Check(lCaught, 'Direct exception must be caught');
          except
            on E: Exception do
              lFailure := E;
          end;
          lFinished.Set;
        end);
        // Debugger pauses must not expire a wall-clock deadline on the main thread.
        lFinished.WaitFor;
        if assigned(lFailure) then
          raise lFailure;
        writeLn('PASS: direct throw and 20 abrupt disconnects caught');
        exit;
      end;
      if (length(aArgs) > 1) and (aArgs[1] = 'reject') then begin
        var lRejected := false;
        try
          new WebSocketClient().ConnectWebSocket(aArgs[0]).Dispose;
        except
          on Exception do
            lRejected := true;
        end;
        Check(lRejected, 'Untrusted TLS certificate must be rejected');
        writeLn('PASS: untrusted TLS certificate rejected');
        exit;
      end;
      if length(aArgs) > 0 then begin
        var lSecure := new WebSocketClient().ConnectWebSocket(aArgs[0]);
        lSecure.SendText('InternetPack secure WebSocket probe');
        Check(lSecure.ReadTextMessage = 'InternetPack secure WebSocket probe', 'Secure echo');
        lSecure.Dispose;
        writeLn('PASS: secure WebSocket handshake and text echo');
        exit;
      end;
      var lHeaders := new Dictionary<String, String>;
      lHeaders['X-IP-Test'] := 'native';
      {$IF ECHOES}
      CheckAsyncTransport(lHeaders);
      {$ENDIF}
      var lSocket := new WebSocketClient().ConnectWebSocket('ws://127.0.0.1:18765/', lHeaders);
      lSocket.SendText('é ocean');
      Check(lSocket.ReadTextMessage = 'é ocean', 'Fragmented UTF-8 text and ping');
      var lBytes := new Byte[40000];
      for i: Integer := 0 to lBytes.Length - 1 do
        lBytes[i] := Byte(i mod 251);
      lSocket.SendBinary(lBytes);
      var lReply := lSocket.ReadMessage;
      Check((lReply.Opcode = WebSocketOpcode.Binary) and (lReply.Payload.Length = lBytes.Length), 'Binary length and type');
      for i: Integer := 0 to lBytes.Length - 1 do
        Check(lReply.Payload[i] = lBytes[i], 'Binary contents');
      lSocket.SendText('');
      Check(lSocket.ReadTextMessage = '', 'Empty message');
      var lWritersDone := new &Event;
      var lWriters := lSocket;
      Thread.Async(-> begin
        for i: Integer := 1 to 20 do
          lWriters.SendText('async-' + i.ToString);
        lWritersDone.Set;
      end);
      for i: Integer := 1 to 20 do
        lSocket.SendText('main-' + i.ToString);
      var lReplies := new HashSet<String>;
      for i: Integer := 1 to 40 do
        Check(lReplies.Add(lSocket.ReadTextMessage), 'Concurrent sends delivered once');
      Check(lWritersDone.WaitFor(5000), 'Concurrent writer finished');
      Check(lReplies.Count = 40, 'All concurrent messages received');
      lSocket.SendText('close');
      Check(lSocket.ReadTextMessage = nil, 'Peer close');
      lSocket.Dispose;

      lSocket := new WebSocketClient().ConnectWebSocket('ws://127.0.0.1:18765/', lHeaders);
      var lDone := new &Event;
      var lStarted := new &Event;
      var lReading := lSocket;
      Thread.Async(-> begin
        lStarted.Set;
        try
          lReading.ReadMessage;
        except
          on Exception do begin end;
        end;
        lDone.Set;
      end);
      lStarted.WaitFor;
      Thread.Sleep(100);
      lSocket.Dispose;
      Check(lDone.WaitFor(5000), 'Dispose must unblock receive');
      lSocket.Dispose;
      writeLn('PASS: platform headers, fragmented UTF-8, binary, empty messages, peer close, and receive cancellation');
    end;
  end;
end.
