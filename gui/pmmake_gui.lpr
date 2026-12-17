(*
MIT License

Copyright (c) 2026 by.LaoZhang qq600585

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*)
program pmmake_gui;

{ Graphic front end for pascal_make.  Same engine as the command line build,
  the only difference is where the log lines go. }

{$IFDEF FPC}
  {$mode delphi}{$H+}
{$ENDIF}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, PM.UI.Main;

// No project .res file is shipped, so the compiler directive that would ask for
// one is left out: asking for a missing $R file is a hard build error.  The
// form stream comes from PM.UI.Main.lfm through the {$R *.lfm} in that unit.

begin
  RequireDerivedFormResource := True;
  { Auto scaling is switched off on purpose.  LCL scales the form and its anchored
    children separately at non 96 DPI, and on GTK2 that leaves the children
    larger than the client area (measured: a 1040x640 client held a 1644x770
    memo).  The layout is anchored, so window resizing still works and the
    designed 1:1 geometry is kept on every desktop. }
  Application.Scaled := False;
  Application.Initialize;
  Application.CreateForm(TfrmMain, frmMain);
  Application.Run;
end.
