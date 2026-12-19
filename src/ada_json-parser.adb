--  SPDX-License-Identifier: 0BSD

with Ada.Characters.Handling;
with Ada_JSON.Internal;
with Interfaces;

package body Ada_JSON.Parser is

   use Ada.Strings.Unbounded;
   use type Interfaces.Unsigned_64;

   Max_Depth : constant := 512;

   type Parser_State is record
      Idx       : Integer := 1;
      Last      : Integer := 0;
      Line      : Positive := 1;
      Column    : Positive := 1;
      Depth     : Natural := 0;
      Has_Error : Boolean := False;
      Err       : Parsing_Error;
   end record;

   procedure Set_Error
     (S   : in out Parser_State;
      Msg : String);

   function At_End (S : Parser_State) return Boolean;
   function Current (S : Parser_State; Input : String) return Character;
   procedure Advance (S : in out Parser_State; Input : String);
   procedure Skip_Whitespace (S : in out Parser_State; Input : String);

   procedure Append_UTF8
     (Buf        : in out Unbounded_String;
      Code_Point : Interfaces.Unsigned_32);

   function Parse_Hex4
     (S     : in out Parser_State;
      Input : String;
      Value : out Interfaces.Unsigned_32) return Boolean;

   procedure Parse_String_Token
     (S           : in out Parser_State;
      Input       : String;
      Used_Buffer : out Boolean;
      Slice_First : out Positive;
      Slice_Last  : out Natural;
      Buf         : out Unbounded_String);

   function Parse_Number
     (S     : in out Parser_State;
      Input : String) return JSON_Value;

   function Parse_Literal
     (S        : in out Parser_State;
      Input    : String;
      Expected : String;
      Result   : JSON_Value) return JSON_Value;

   function Parse_Array
     (S     : in out Parser_State;
      Input : String) return JSON_Value;

   function Parse_Object
     (S     : in out Parser_State;
      Input : String) return JSON_Value;

   function Parse_Value
     (S     : in out Parser_State;
      Input : String) return JSON_Value;

   ---------------
   -- Set_Error --
   ---------------

   procedure Set_Error
     (S   : in out Parser_State;
      Msg : String) is
   begin
      if not S.Has_Error then
         S.Has_Error := True;
         S.Err :=
           (Line    => S.Line,
            Column  => S.Column,
            Message => To_Unbounded_String (Msg));
      end if;
   end Set_Error;

   ------------
   -- At_End --
   ------------

   function At_End (S : Parser_State) return Boolean is
   begin
      return S.Idx > S.Last;
   end At_End;

   -------------
   -- Current --
   -------------

   function Current (S : Parser_State; Input : String) return Character is
   begin
      return Input (S.Idx);
   end Current;

   -------------
   -- Advance --
   -------------

   procedure Advance (S : in out Parser_State; Input : String) is
   begin
      if S.Idx <= S.Last then
         if Input (S.Idx) = ASCII.LF then
            S.Line := S.Line + 1;
            S.Column := 1;
         else
            S.Column := S.Column + 1;
         end if;
         S.Idx := S.Idx + 1;
      end if;
   end Advance;

   ---------------------
   -- Skip_Whitespace --
   ---------------------

   procedure Skip_Whitespace (S : in out Parser_State; Input : String) is
      I    : Integer := S.Idx;
      Last : constant Integer := S.Last;
      Line : Positive := S.Line;
      Col  : Positive := S.Column;
   begin
      while I <= Last loop
         case Input (I) is
            when ' ' | ASCII.HT | ASCII.CR =>
               Col := Col + 1;
            when ASCII.LF =>
               Line := Line + 1;
               Col := 1;
            when others =>
               exit;
         end case;
         I := I + 1;
      end loop;
      S.Idx := I;
      S.Line := Line;
      S.Column := Col;
   end Skip_Whitespace;

   -----------------
   -- Append_UTF8 --
   -----------------

   procedure Append_UTF8
     (Buf        : in out Unbounded_String;
      Code_Point : Interfaces.Unsigned_32)
   is
      use Interfaces;
   begin
      if Code_Point <= 16#7F# then
         Append (Buf, Character'Val (Natural (Code_Point)));
      elsif Code_Point <= 16#7FF# then
         Append
           (Buf,
            Character'Val (Natural (16#C0# or Shift_Right (Code_Point, 6))));
         Append
           (Buf,
            Character'Val (Natural (16#80# or (Code_Point and 16#3F#))));
      elsif Code_Point <= 16#FFFF# then
         Append
           (Buf,
            Character'Val (Natural (16#E0# or Shift_Right (Code_Point, 12))));
         Append
           (Buf,
            Character'Val
              (Natural (16#80# or (Shift_Right (Code_Point, 6) and 16#3F#))));
         Append
           (Buf,
            Character'Val (Natural (16#80# or (Code_Point and 16#3F#))));
      else
         Append
           (Buf,
            Character'Val (Natural (16#F0# or Shift_Right (Code_Point, 18))));
         Append
           (Buf,
            Character'Val
              (Natural (16#80# or (Shift_Right (Code_Point, 12) and 16#3F#))));
         Append
           (Buf,
            Character'Val
              (Natural (16#80# or (Shift_Right (Code_Point, 6) and 16#3F#))));
         Append
           (Buf,
            Character'Val (Natural (16#80# or (Code_Point and 16#3F#))));
      end if;
   end Append_UTF8;

   ----------------
   -- Parse_Hex4 --
   ----------------

   function Parse_Hex4
     (S     : in out Parser_State;
      Input : String;
      Value : out Interfaces.Unsigned_32) return Boolean
   is
      use Interfaces;
      Acc : Unsigned_32 := 0;
      C   : Character;
      Dig : Unsigned_32;
   begin
      Value := 0;
      for I in 1 .. 4 loop
         if At_End (S) then
            Set_Error (S, "Incomplete \uXXXX escape sequence");
            return False;
         end if;
         C := Current (S, Input);
         if C in '0' .. '9' then
            Dig := Unsigned_32 (Character'Pos (C) - Character'Pos ('0'));
         elsif C in 'a' .. 'f' then
            Dig := Unsigned_32 (Character'Pos (C) - Character'Pos ('a') + 10);
         elsif C in 'A' .. 'F' then
            Dig := Unsigned_32 (Character'Pos (C) - Character'Pos ('A') + 10);
         else
            Set_Error (S, "Invalid hex digit in \uXXXX escape sequence");
            return False;
         end if;
         Acc := Shift_Left (Acc, 4) or Dig;
         Advance (S, Input);
      end loop;
      Value := Acc;
      return True;
   end Parse_Hex4;

   ------------------------
   -- Parse_String_Token --
   ------------------------

   procedure Parse_String_Token
     (S           : in out Parser_State;
      Input       : String;
      Used_Buffer : out Boolean;
      Slice_First : out Positive;
      Slice_Last  : out Natural;
      Buf         : out Unbounded_String)
   is
      use Interfaces;
      C              : Character;
      CP             : Unsigned_32;
      Low            : Unsigned_32;
      First_Char_Idx : Integer;
      Chunk_Start    : Integer;
   begin
      Used_Buffer := False;
      Slice_First := 1;
      Slice_Last  := 0;
      Buf         := Null_Unbounded_String;

      if At_End (S) or else Current (S, Input) /= '"' then
         Set_Error (S, "Expected '""'");
         return;
      end if;
      Advance (S, Input);

      First_Char_Idx := S.Idx;
      Chunk_Start := S.Idx;

      while not At_End (S) loop
         declare
            I    : Integer := S.Idx;
            Last : constant Integer := S.Last;
            Col  : Positive := S.Column;
         begin
            while I <= Last loop
               C := Input (I);
               exit when C < ' ' or else Character'Pos (C) >= 16#80#
                 or else C = '"' or else C = '\';
               I := I + 1;
               Col := Col + 1;
            end loop;
            S.Idx := I;
            S.Column := Col;
         end;

         if At_End (S) then
            exit;
         end if;

         C := Current (S, Input);
         if C = '"' then
            if not Used_Buffer then
               Slice_First := First_Char_Idx;
               Slice_Last := S.Idx - 1;
            elsif S.Idx > Chunk_Start then
               Append (Buf, Input (Chunk_Start .. S.Idx - 1));
            end if;
            Advance (S, Input);
            return;
         elsif Character'Pos (C) < 16#20# then
            Set_Error (S, "Unescaped control character in string");
            return;
         elsif Character'Pos (C) >= 16#80# then
            declare
               B1 : constant Natural := Character'Pos (C);
               B2 : Natural;
               B3 : Natural;
               B4 : Natural;

               function Is_Cont (X : Natural) return Boolean is
                 (X in 16#80# .. 16#BF#);

               function Next_Byte (Out_Byte : out Natural) return Boolean is
               begin
                  if At_End (S) then
                     Out_Byte := 0;
                     return False;
                  end if;
                  Out_Byte := Character'Pos (Current (S, Input));
                  return True;
               end Next_Byte;
            begin
               Advance (S, Input);
               if B1 in 16#C2# .. 16#DF# then
                  if not Next_Byte (B2) or else not Is_Cont (B2) then
                     Set_Error (S, "Invalid UTF-8 sequence in string");
                     return;
                  end if;
                  Advance (S, Input);
               elsif B1 in 16#E0# .. 16#EF# then
                  if not Next_Byte (B2) then
                     Set_Error (S, "Invalid UTF-8 sequence in string");
                     return;
                  end if;
                  Advance (S, Input);
                  if not Next_Byte (B3) or else not Is_Cont (B3) then
                     Set_Error (S, "Invalid UTF-8 sequence in string");
                     return;
                  end if;
                  if (B1 = 16#E0# and then B2 not in 16#A0# .. 16#BF#)
                    or else (B1 = 16#ED# and then B2 not in 16#80# .. 16#9F#)
                    or else (B1 /= 16#E0#
                             and then B1 /= 16#ED#
                             and then not Is_Cont (B2))
                  then
                     Set_Error (S, "Invalid UTF-8 sequence in string");
                     return;
                  end if;
                  Advance (S, Input);
               elsif B1 in 16#F0# .. 16#F4# then
                  if not Next_Byte (B2) then
                     Set_Error (S, "Invalid UTF-8 sequence in string");
                     return;
                  end if;
                  Advance (S, Input);
                  if not Next_Byte (B3) or else not Is_Cont (B3) then
                     Set_Error (S, "Invalid UTF-8 sequence in string");
                     return;
                  end if;
                  Advance (S, Input);
                  if not Next_Byte (B4) or else not Is_Cont (B4) then
                     Set_Error (S, "Invalid UTF-8 sequence in string");
                     return;
                  end if;
                  if (B1 = 16#F0# and then B2 not in 16#90# .. 16#BF#)
                    or else (B1 = 16#F4# and then B2 not in 16#80# .. 16#8F#)
                    or else (B1 in 16#F1# .. 16#F3# and then not Is_Cont (B2))
                  then
                     Set_Error (S, "Invalid UTF-8 sequence in string");
                     return;
                  end if;
                  Advance (S, Input);
               else
                  Set_Error (S, "Invalid UTF-8 sequence in string");
                  return;
               end if;
            end;
         elsif C = '\' then
            if not Used_Buffer then
               Used_Buffer := True;
            end if;
            if S.Idx > Chunk_Start then
               Append (Buf, Input (Chunk_Start .. S.Idx - 1));
            end if;

            Advance (S, Input);  -- consume '\'
            if At_End (S) then
               Set_Error (S, "Unterminated escape sequence");
               return;
            end if;
            C := Current (S, Input);
            case C is
               when '"' =>
                  Append (Buf, '"');
                  Advance (S, Input);
               when '\' =>
                  Append (Buf, '\');
                  Advance (S, Input);
               when '/' =>
                  Append (Buf, '/');
                  Advance (S, Input);
               when 'b' =>
                  Append (Buf, ASCII.BS);
                  Advance (S, Input);
               when 'f' =>
                  Append (Buf, ASCII.FF);
                  Advance (S, Input);
               when 'n' =>
                  Append (Buf, ASCII.LF);
                  Advance (S, Input);
               when 'r' =>
                  Append (Buf, ASCII.CR);
                  Advance (S, Input);
               when 't' =>
                  Append (Buf, ASCII.HT);
                  Advance (S, Input);
               when 'u' =>
                  Advance (S, Input);
                  if not Parse_Hex4 (S, Input, CP) then
                     return;
                  end if;
                  if CP in 16#D800# .. 16#DBFF# then
                     if At_End (S) or else Current (S, Input) /= '\' then
                        Set_Error (S, "Lone high surrogate in string");
                        return;
                     end if;
                     Advance (S, Input);
                     if At_End (S) or else Current (S, Input) /= 'u' then
                        Set_Error (S, "Lone high surrogate in string");
                        return;
                     end if;
                     Advance (S, Input);
                     if not Parse_Hex4 (S, Input, Low) then
                        return;
                     end if;
                     if Low not in 16#DC00# .. 16#DFFF# then
                        Set_Error (S, "Invalid low surrogate in string");
                        return;
                     end if;
                     CP :=
                       16#10000#
                       + Shift_Left (CP - 16#D800#, 10)
                       + (Low - 16#DC00#);
                     Append_UTF8 (Buf, CP);
                  elsif CP in 16#DC00# .. 16#DFFF# then
                     Set_Error (S, "Lone low surrogate in string");
                     return;
                  else
                     Append_UTF8 (Buf, CP);
                  end if;
               when others =>
                  Set_Error (S, "Invalid escape sequence '\" & C & "'");
                  return;
            end case;
            Chunk_Start := S.Idx;
         else
            Advance (S, Input);
         end if;
      end loop;

      Set_Error (S, "Unterminated string literal");
   end Parse_String_Token;

   ------------------
   -- Parse_Number --
   ------------------

   function Parse_Number
     (S     : in out Parser_State;
      Input : String) return JSON_Value
   is
      use type Int_64;
      Start_Idx : constant Integer := S.Idx;
      Is_Neg    : Boolean := False;
      Is_Float  : Boolean := False;
      End_Idx   : Integer;
   begin
      if not At_End (S) and then Current (S, Input) = '-' then
         Is_Neg := True;
         Advance (S, Input);
      end if;

      if At_End (S) then
         Set_Error (S, "Expected digit in number");
         return JSON_Null;
      end if;

      if Current (S, Input) = '0' then
         Advance (S, Input);
         if not At_End (S) and then Current (S, Input) in '0' .. '9' then
            Set_Error (S, "Leading zeros are not allowed in JSON numbers");
            return JSON_Null;
         end if;
      elsif Current (S, Input) in '1' .. '9' then
         Advance (S, Input);
         while not At_End (S) and then Current (S, Input) in '0' .. '9' loop
            Advance (S, Input);
         end loop;
      else
         Set_Error (S, "Expected digit in number");
         return JSON_Null;
      end if;

      if not At_End (S) and then Current (S, Input) = '.' then
         Is_Float := True;
         Advance (S, Input);
         if At_End (S) or else Current (S, Input) not in '0' .. '9' then
            Set_Error (S, "Expected digit after decimal point");
            return JSON_Null;
         end if;
         while not At_End (S) and then Current (S, Input) in '0' .. '9' loop
            Advance (S, Input);
         end loop;
      end if;

      if not At_End (S)
        and then (Current (S, Input) = 'e' or else Current (S, Input) = 'E')
      then
         Is_Float := True;
         Advance (S, Input);
         if not At_End (S)
           and then (Current (S, Input) = '+' or else Current (S, Input) = '-')
         then
            Advance (S, Input);
         end if;
         if At_End (S) or else Current (S, Input) not in '0' .. '9' then
            Set_Error (S, "Expected digit in exponent");
            return JSON_Null;
         end if;
         while not At_End (S) and then Current (S, Input) in '0' .. '9' loop
            Advance (S, Input);
         end loop;
      end if;

      End_Idx := S.Idx - 1;

      if not Is_Float then
         declare
            Max_Pos   : constant Interfaces.Unsigned_64 :=
              Interfaces.Unsigned_64 (Int_64'Last);
            Max_Neg   : constant Interfaces.Unsigned_64 := Max_Pos + 1;
            Limit     : constant Interfaces.Unsigned_64 :=
              (if Is_Neg then Max_Neg else Max_Pos);
            Dig_Start : constant Integer :=
              (if Is_Neg then Start_Idx + 1 else Start_Idx);
            Acc       : Interfaces.Unsigned_64 := 0;
            Overflow  : Boolean := False;
            Dig       : Interfaces.Unsigned_64;
         begin
            for I in Dig_Start .. End_Idx loop
               Dig :=
                 Interfaces.Unsigned_64
                   (Character'Pos (Input (I)) - Character'Pos ('0'));
               if Acc > (Limit - Dig) / 10 then
                  Overflow := True;
                  exit;
               end if;
               Acc := Acc * 10 + Dig;
            end loop;

            if not Overflow then
               if Is_Neg then
                  if Acc = Max_Neg then
                     return Create (Int_64'First);
                  else
                     return Create (-Int_64 (Acc));
                  end if;
               else
                  return Create (Int_64 (Acc));
               end if;
            end if;
         end;
      end if;

      if Is_Float then
         declare
            Pow10 : constant array (0 .. 22) of Long_Float :=
              (0  => 1.0E0,  1  => 1.0E1,  2  => 1.0E2,  3  => 1.0E3,
               4  => 1.0E4,  5  => 1.0E5,  6  => 1.0E6,  7  => 1.0E7,
               8  => 1.0E8,  9  => 1.0E9,  10 => 1.0E10, 11 => 1.0E11,
               12 => 1.0E12, 13 => 1.0E13, 14 => 1.0E14, 15 => 1.0E15,
               16 => 1.0E16, 17 => 1.0E17, 18 => 1.0E18, 19 => 1.0E19,
               20 => 1.0E20, 21 => 1.0E21, 22 => 1.0E22);
            Pos       : Integer := (if Is_Neg then Start_Idx + 1 else Start_Idx);
            Mant      : Interfaces.Unsigned_64 := 0;
            Sig_Digs  : Natural := 0;
            Frac_Digs : Integer := 0;
            Exp_Val   : Integer := 0;
            Exp_Neg   : Boolean := False;
            Saw_Dot   : Boolean := False;
            Fast_Ok   : Boolean := True;
            C         : Character;
            Dig       : Natural;
         begin
            while Pos <= End_Idx loop
               C := Input (Pos);
               if C in '0' .. '9' then
                  Dig := Character'Pos (C) - Character'Pos ('0');
                  if Sig_Digs = 0 and then Dig = 0 then
                     if Saw_Dot then
                        Frac_Digs := Frac_Digs + 1;
                     end if;
                  else
                     Sig_Digs := Sig_Digs + 1;
                     if Sig_Digs > 15 then
                        Fast_Ok := False;
                        exit;
                     end if;
                     Mant := Mant * 10 + Interfaces.Unsigned_64 (Dig);
                     if Saw_Dot then
                        Frac_Digs := Frac_Digs + 1;
                     end if;
                  end if;
               elsif C = '.' then
                  Saw_Dot := True;
               elsif C = 'e' or else C = 'E' then
                  Pos := Pos + 1;
                  if Pos <= End_Idx then
                     if Input (Pos) = '-' then
                        Exp_Neg := True;
                        Pos := Pos + 1;
                     elsif Input (Pos) = '+' then
                        Pos := Pos + 1;
                     end if;
                  end if;
                  while Pos <= End_Idx loop
                     Dig := Character'Pos (Input (Pos)) - Character'Pos ('0');
                     if Exp_Val > 1000 then
                        Fast_Ok := False;
                        exit;
                     end if;
                     Exp_Val := Exp_Val * 10 + Dig;
                     Pos := Pos + 1;
                  end loop;
                  exit;
               end if;
               Pos := Pos + 1;
            end loop;

            if Fast_Ok then
               if Mant = 0 then
                  declare
                     F : Long_Float := 0.0;
                  begin
                     if Is_Neg then
                        F := -F;
                     end if;
                     return Create (F);
                  end;
               else
                  declare
                     Signed_Exp : constant Integer :=
                       (if Exp_Neg then -Exp_Val else Exp_Val) - Frac_Digs;
                     F          : Long_Float;
                  begin
                     if Signed_Exp in -22 .. 22 then
                        if Signed_Exp >= 0 then
                           F := Long_Float (Mant) * Pow10 (Signed_Exp);
                        else
                           F := Long_Float (Mant) / Pow10 (-Signed_Exp);
                        end if;
                        if Is_Neg then
                           F := -F;
                        end if;
                        return Create (F);
                     end if;
                  end;
               end if;
            end if;
         end;
      end if;

      declare
         F : Long_Float;
      begin
         F := Long_Float'Value (Input (Start_Idx .. End_Idx));
         if not F'Valid then
            Set_Error (S, "Numeric value out of Long_Float range");
            return JSON_Null;
         end if;
         return Create (F);
      exception
         when Constraint_Error =>
            Set_Error (S, "Numeric value out of Long_Float range");
            return JSON_Null;
      end;
   end Parse_Number;

   -------------------
   -- Parse_Literal --
   -------------------

   function Parse_Literal
     (S        : in out Parser_State;
      Input    : String;
      Expected : String;
      Result   : JSON_Value) return JSON_Value is
   begin
      for C of Expected loop
         if At_End (S) or else Current (S, Input) /= C then
            Set_Error (S, "Expected '" & Expected & "'");
            return JSON_Null;
         end if;
         Advance (S, Input);
      end loop;
      return Result;
   end Parse_Literal;

   -----------------
   -- Parse_Array --
   -----------------

   function Parse_Array
     (S     : in out Parser_State;
      Input : String) return JSON_Value
   is
      Res  : constant JSON_Value := Create (Empty_Array);
      Elem : JSON_Value;
   begin
      if S.Depth >= Max_Depth then
         Set_Error (S, "Maximum nesting depth exceeded");
         return JSON_Null;
      end if;

      Advance (S, Input);  -- consume '['
      S.Depth := S.Depth + 1;

      Skip_Whitespace (S, Input);
      if not At_End (S) and then Current (S, Input) = ']' then
         Advance (S, Input);
         S.Depth := S.Depth - 1;
         return Res;
      end if;
      Res.Data.Arr_Value.Vals.Reserve_Capacity (4);

      loop
         Skip_Whitespace (S, Input);
         if At_End (S) then
            Set_Error (S, "Unterminated array");
            S.Depth := S.Depth - 1;
            return JSON_Null;
         end if;

         Elem := Parse_Value (S, Input);
         if S.Has_Error then
            S.Depth := S.Depth - 1;
            return JSON_Null;
         end if;
         Res.Data.Arr_Value.Vals.Append (Elem);

         Skip_Whitespace (S, Input);
         if At_End (S) then
            Set_Error (S, "Unterminated array");
            S.Depth := S.Depth - 1;
            return JSON_Null;
         elsif Current (S, Input) = ',' then
            Advance (S, Input);
            Skip_Whitespace (S, Input);
            if not At_End (S) and then Current (S, Input) = ']' then
               Set_Error (S, "Trailing comma in array");
               S.Depth := S.Depth - 1;
               return JSON_Null;
            end if;
         elsif Current (S, Input) = ']' then
            Advance (S, Input);
            S.Depth := S.Depth - 1;
            return Res;
         else
            Set_Error (S, "Expected ',' or ']' in array");
            S.Depth := S.Depth - 1;
            return JSON_Null;
         end if;
      end loop;
   end Parse_Array;

   ------------------
   -- Parse_Object --
   ------------------

   function Parse_Object
     (S     : in out Parser_State;
      Input : String) return JSON_Value
   is
      Obj         : constant JSON_Value := Create_Object;
      Used_Buffer : Boolean;
      Slice_First : Positive;
      Slice_Last  : Natural;
      Key_Buf     : Unbounded_String;
      Val         : JSON_Value;
   begin
      if S.Depth >= Max_Depth then
         Set_Error (S, "Maximum nesting depth exceeded");
         return JSON_Null;
      end if;

      Advance (S, Input);  -- consume '{'
      S.Depth := S.Depth + 1;

      Skip_Whitespace (S, Input);
      if not At_End (S) and then Current (S, Input) = '}' then
         Advance (S, Input);
         S.Depth := S.Depth - 1;
         return Obj;
      end if;
      Obj.Data.Obj_Value.Reserve_Capacity (8);

      loop
         Skip_Whitespace (S, Input);
         if At_End (S) then
            Set_Error (S, "Unterminated object");
            S.Depth := S.Depth - 1;
            return JSON_Null;
         end if;

         if Current (S, Input) /= '"' then
            Set_Error (S, "Expected string key in object");
            S.Depth := S.Depth - 1;
            return JSON_Null;
         end if;

         Parse_String_Token
           (S, Input, Used_Buffer, Slice_First, Slice_Last, Key_Buf);
         if S.Has_Error then
            S.Depth := S.Depth - 1;
            return JSON_Null;
         end if;

         Skip_Whitespace (S, Input);
         if At_End (S) or else Current (S, Input) /= ':' then
            Set_Error (S, "Expected ':' after object key");
            S.Depth := S.Depth - 1;
            return JSON_Null;
         end if;
         Advance (S, Input);

         Skip_Whitespace (S, Input);
         if At_End (S) then
            Set_Error (S, "Expected value after ':'");
            S.Depth := S.Depth - 1;
            return JSON_Null;
         end if;

         Val := Parse_Value (S, Input);
         if S.Has_Error then
            S.Depth := S.Depth - 1;
            return JSON_Null;
         end if;

         if not Used_Buffer then
            if Slice_First > Slice_Last then
               Ada_JSON.Internal.Set_Field_Trusted (Obj, "", Val);
            else
               Ada_JSON.Internal.Set_Field_Trusted
                 (Obj, Input (Slice_First .. Slice_Last), Val);
            end if;
         else
            Ada_JSON.Internal.Set_Field_Trusted (Obj, To_String (Key_Buf), Val);
         end if;

         Skip_Whitespace (S, Input);
         if At_End (S) then
            Set_Error (S, "Unterminated object");
            S.Depth := S.Depth - 1;
            return JSON_Null;
         elsif Current (S, Input) = ',' then
            Advance (S, Input);
            Skip_Whitespace (S, Input);
            if not At_End (S) and then Current (S, Input) = '}' then
               Set_Error (S, "Trailing comma in object");
               S.Depth := S.Depth - 1;
               return JSON_Null;
            end if;
         elsif Current (S, Input) = '}' then
            Advance (S, Input);
            S.Depth := S.Depth - 1;
            return Obj;
         else
            Set_Error (S, "Expected ',' or '}' in object");
            S.Depth := S.Depth - 1;
            return JSON_Null;
         end if;
      end loop;
   end Parse_Object;

   -----------------
   -- Parse_Value --
   -----------------

   function Parse_Value
     (S     : in out Parser_State;
      Input : String) return JSON_Value
   is
      C : Character;
   begin
      if At_End (S) then
         Set_Error (S, "Unexpected end of JSON input");
         return JSON_Null;
      end if;

      C := Current (S, Input);
      case C is
         when '{' =>
            return Parse_Object (S, Input);
         when '[' =>
            return Parse_Array (S, Input);
         when '"' =>
            declare
               Used_Buffer : Boolean;
               Slice_First : Positive;
               Slice_Last  : Natural;
               Str_Buf     : Unbounded_String;
            begin
               Parse_String_Token
                 (S, Input, Used_Buffer, Slice_First, Slice_Last, Str_Buf);
               if S.Has_Error then
                  return JSON_Null;
               end if;
               if not Used_Buffer then
                  if Slice_First > Slice_Last then
                     return
                       Ada_JSON.Internal.Create_Trusted_String
                         (UTF8_String'(""));
                  else
                     return
                       Ada_JSON.Internal.Create_Trusted_String
                         (Input (Slice_First .. Slice_Last));
                  end if;
               else
                  return Ada_JSON.Internal.Create_Trusted_String (Str_Buf);
               end if;
            end;
         when 't' =>
            return Parse_Literal (S, Input, "true", Create (True));
         when 'f' =>
            return Parse_Literal (S, Input, "false", Create (False));
         when 'n' =>
            return Parse_Literal (S, Input, "null", JSON_Null);
         when '-' | '0' .. '9' =>
            return Parse_Number (S, Input);
         when others =>
            if Ada.Characters.Handling.Is_Graphic (C) then
               Set_Error (S, "Unexpected character '" & C & "'");
            else
               Set_Error (S, "Unexpected control character");
            end if;
            return JSON_Null;
      end case;
   end Parse_Value;

   -----------
   -- Parse --
   -----------

   function Parse (Input : UTF8_String) return Read_Result is
      S   : Parser_State;
      Val : JSON_Value;
   begin
      S.Idx := Input'First;
      S.Last := Input'Last;

      if Input'Length >= 3
        and then Input (Input'First) = Character'Val (16#EF#)
        and then Input (Input'First + 1) = Character'Val (16#BB#)
        and then Input (Input'First + 2) = Character'Val (16#BF#)
      then
         S.Idx := Input'First + 3;
      end if;

      Skip_Whitespace (S, Input);
      if At_End (S) then
         Set_Error (S, "Empty JSON input");
         return (Success => False, Error => S.Err);
      end if;

      Val := Parse_Value (S, Input);
      if S.Has_Error then
         return (Success => False, Error => S.Err);
      end if;

      Skip_Whitespace (S, Input);
      if not At_End (S) then
         Set_Error (S, "Unexpected trailing content after JSON value");
         return (Success => False, Error => S.Err);
      end if;

      return (Success => True, Value => Val);
   end Parse;

end Ada_JSON.Parser;
