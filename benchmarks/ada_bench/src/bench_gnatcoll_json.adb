--  SPDX-License-Identifier: 0BSD

with Ada.Command_Line;
with Ada.Real_Time;
with Ada.Streams.Stream_IO;
with Ada.Strings;
with Ada.Strings.Fixed;
with Ada.Text_IO;
with GNATCOLL.JSON;

procedure Bench_GNATCOLL_JSON is
   use Ada.Real_Time;
   use GNATCOLL.JSON;

   function Get_Data_Dir return String is
   begin
      if Ada.Command_Line.Argument_Count >= 1 then
         declare
            Arg : constant String := Ada.Command_Line.Argument (1);
         begin
            if Arg'Length > 0 and then Arg (Arg'Last) = '/' then
               return Arg;
            else
               return Arg & "/";
            end if;
         end;
      else
         return "data/";
      end if;
   end Get_Data_Dir;

   function Load_File (Path : String) return String is
      package SIO renames Ada.Streams.Stream_IO;
      F : SIO.File_Type;
   begin
      SIO.Open (F, SIO.In_File, Path);
      declare
         Buf : String (1 .. Natural (SIO.Size (F)));
      begin
         String'Read (SIO.Stream (F), Buf);
         SIO.Close (F);
         return Buf;
      end;
   end Load_File;

   function Trim_Img (N : Integer) return String is
   begin
      return Ada.Strings.Fixed.Trim (Integer'Image (N), Ada.Strings.Left);
   end Trim_Img;

   procedure Report
     (Label : String;
      Bytes : Natural;
      Iters : Positive;
      Secs  : Duration)
   is
      Ms : constant Long_Float :=
        Long_Float (Secs) * 1000.0 / Long_Float (Iters);
      MB : constant Long_Float :=
        (Long_Float (Bytes) * Long_Float (Iters) / (1024.0 * 1024.0))
        / Long_Float (Secs);
   begin
      Ada.Text_IO.Put_Line
        (Label & " ms/iter=" & Long_Float'Image (Ms)
         & " MB/s=" & Long_Float'Image (MB));
   end Report;

   Data_Dir : constant String := Get_Data_Dir;
   Input_A  : constant String := Load_File (Data_Dir & "workload_a.json");
   Input_B  : constant String := Load_File (Data_Dir & "workload_b.json");
   Input_C  : constant String := Load_File (Data_Dir & "workload_c.json");

   T0, T1  : Time;
   V       : JSON_Value;
   Sum     : Long_Long_Integer := 0;
   Len_A   : Natural := 0;
   Sink    : Natural := 0;
begin
   --  Workload A
   V := Read (Input_A, "A");
   T0 := Clock;
   for Iter in 1 .. 20 loop
      V := Read (Input_A, "A");
      Sink := Sink + Length (JSON_Array'(V.Get));
   end loop;
   T1 := Clock;
   Report ("A_Parse", Input_A'Length, 20, To_Duration (T1 - T0));

   T0 := Clock;
   for Iter in 1 .. 20 loop
      declare
         Arr : constant JSON_Array := V.Get;
      begin
         for I in 1 .. Length (Arr) loop
            declare
               Obj : constant JSON_Value := Get (Arr, I);
            begin
               Sum := Sum + Long_Long_Integer'(Obj.Get ("id").Get);
               Sum := Sum + Long_Long_Integer'(Obj.Get ("uid").Get);
               if Obj.Has_Field ("role")
                 and then Boolean'(Obj.Get ("active"))
               then
                  Len_A := Len_A + UTF8_String'(Obj.Get ("name"))'Length;
               end if;
            end;
         end loop;
      end;
   end loop;
   T1 := Clock;
   Report ("A_Lookup", Input_A'Length, 20, To_Duration (T1 - T0));

   declare
      W : constant String := Write (V, Compact => True);
   begin
      Sink := Sink + W'Length;
   end;
   T0 := Clock;
   for Iter in 1 .. 20 loop
      declare
         S : constant String := Write (V, Compact => True);
      begin
         Sink := Sink + S'Length;
      end;
   end loop;
   T1 := Clock;
   Report ("A_Write", Input_A'Length, 20, To_Duration (T1 - T0));

   --  Workload B
   V := Read (Input_B, "B");
   T0 := Clock;
   for Iter in 1 .. 100 loop
      V := Read (Input_B, "B");
      Sink := Sink + (if V.Has_Field ("field_1") then 1 else 0);
   end loop;
   T1 := Clock;
   Report ("B_Parse", Input_B'Length, 100, To_Duration (T1 - T0));

   T0 := Clock;
   for Iter in 1 .. 50 loop
      for K in 1 .. 10_000 loop
         declare
            Idx : constant Positive := ((K - 1) mod 2000) + 1;
         begin
            Sum :=
              Sum + Long_Long_Integer'(V.Get ("field_" & Trim_Img (Idx)).Get);
         end;
      end loop;
   end loop;
   T1 := Clock;
   Report ("B_Lookup10k", Input_B'Length, 50, To_Duration (T1 - T0));

   T0 := Clock;
   for Iter in 1 .. 100 loop
      declare
         S : constant String := Write (V, Compact => True);
      begin
         Sink := Sink + S'Length;
      end;
   end loop;
   T1 := Clock;
   Report ("B_Write", Input_B'Length, 100, To_Duration (T1 - T0));

   --  Workload C
   V := Read (Input_C, "C");
   T0 := Clock;
   for Iter in 1 .. 20 loop
      V := Read (Input_C, "C");
      Sink := Sink + Length (JSON_Array'(V.Get));
   end loop;
   T1 := Clock;
   Report ("C_Parse", Input_C'Length, 20, To_Duration (T1 - T0));

   T0 := Clock;
   for Iter in 1 .. 20 loop
      declare
         S : constant String := Write (V, Compact => True);
      begin
         Sink := Sink + S'Length;
      end;
   end loop;
   T1 := Clock;
   Report ("C_Write", Input_C'Length, 20, To_Duration (T1 - T0));

   Ada.Text_IO.Put_Line
     ("CHECKSUM Sum=" & Long_Long_Integer'Image (Sum)
      & " LenA=" & Natural'Image (Len_A)
      & " Sink=" & Natural'Image (Sink));
end Bench_GNATCOLL_JSON;
