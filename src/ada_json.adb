--  SPDX-License-Identifier: 0BSD

with Ada.Exceptions;
with Ada.Streams.Stream_IO;
with Ada.Strings;
with Ada.Strings.Fixed;
with Ada.Unchecked_Deallocation;
with Ada_JSON.Parser;
with Ada_JSON.Serializer;

package body Ada_JSON is

   use Ada.Strings.Unbounded;
   use type Int_64;

   Index_Threshold : constant := 16;

   procedure Free is new Ada.Unchecked_Deallocation
     (Object => JSON_Value_Record,
      Name   => JSON_Value_Access);

   function Find_Field_Index
     (Data : JSON_Value_Access;
      Key  : UTF8_String) return Natural;

   ------------
   -- Adjust --
   ------------

   overriding procedure Adjust (Object : in out JSON_Value) is
   begin
      if Object.Data /= null then
         Object.Data.Ref_Count := Object.Data.Ref_Count + 1;
      end if;
   end Adjust;

   --------------
   -- Finalize --
   --------------

   overriding procedure Finalize (Object : in out JSON_Value) is
      Ptr : JSON_Value_Access := Object.Data;
   begin
      Object.Data := null;
      if Ptr /= null then
         if Ptr.Ref_Count > 1 then
            Ptr.Ref_Count := Ptr.Ref_Count - 1;
         else
            Free (Ptr);
         end if;
      end if;
   end Finalize;

   ----------------------
   -- Find_Field_Index --
   ----------------------

   function Find_Field_Index
     (Data : JSON_Value_Access;
      Key  : UTF8_String) return Natural
   is
   begin
      if not Data.Obj_Index.Is_Empty then
         declare
            Cur : constant Field_Index_Maps.Cursor := Data.Obj_Index.Find (Key);
         begin
            if Field_Index_Maps.Has_Element (Cur) then
               return Field_Index_Maps.Element (Cur);
            end if;
            return 0;
         end;
      else
         for I in 1 .. Natural (Data.Obj_Value.Length) loop
            if Data.Obj_Value.Constant_Reference (I).Key = Key then
               return I;
            end if;
         end loop;
         return 0;
      end if;
   end Find_Field_Index;

   --------------------------
   -- Format_Parsing_Error --
   --------------------------

   function Format_Parsing_Error (Error : Parsing_Error) return String is
      Line_Str : constant String :=
        Ada.Strings.Fixed.Trim (Natural'Image (Error.Line), Ada.Strings.Left);
      Col_Str  : constant String :=
        Ada.Strings.Fixed.Trim
          (Natural'Image (Error.Column), Ada.Strings.Left);
   begin
      return Line_Str & ":" & Col_Str & ": " & To_String (Error.Message);
   end Format_Parsing_Error;

   ---------
   -- "=" --
   ---------

   function "=" (Left, Right : JSON_Value) return Boolean is
      use type Ada.Containers.Count_Type;
   begin
      if Left.Data = Right.Data then
         return True;
      end if;

      if Left.Kind /= Right.Kind then
         return False;
      end if;

      case Left.Kind is
         when JSON_Null_Type =>
            return True;
         when JSON_Boolean_Type =>
            return Left.Data.Bool_Value = Right.Data.Bool_Value;
         when JSON_Int_Type =>
            return Left.Data.Int_Value = Right.Data.Int_Value;
         when JSON_Float_Type =>
            return Left.Data.Flt_Value = Right.Data.Flt_Value;
         when JSON_String_Type =>
            return Left.Data.Str_Value = Right.Data.Str_Value;
         when JSON_Array_Type =>
            return Left.Data.Arr_Value = Right.Data.Arr_Value;
         when JSON_Object_Type =>
            if Left.Data.Obj_Value.Length /= Right.Data.Obj_Value.Length then
               return False;
            end if;
            for F of Left.Data.Obj_Value loop
               declare
                  Idx : constant Natural :=
                    Find_Field_Index (Right.Data, To_String (F.Key));
               begin
                  if Idx = 0 then
                     return False;
                  end if;
                  if F.Val /= Right.Data.Obj_Value.Constant_Reference (Idx).Val
                  then
                     return False;
                  end if;
               end;
            end loop;
            return True;
      end case;
   end "=";

   ---------
   -- "=" --
   ---------

   function "=" (Left, Right : JSON_Array) return Boolean is
      use type Val_Vectors.Vector;
   begin
      return Left.Vals = Right.Vals;
   end "=";

   ----------
   -- Kind --
   ----------

   function Kind (Val : JSON_Value) return JSON_Value_Type is
   begin
      if Val.Data = null then
         return JSON_Null_Type;
      end if;
      return Val.Data.Kind;
   end Kind;

   --------------
   -- Is_Empty --
   --------------

   function Is_Empty (Val : JSON_Value) return Boolean is
   begin
      case Val.Kind is
         when JSON_Null_Type =>
            return True;
         when JSON_Array_Type =>
            return Val.Data.Arr_Value.Vals.Is_Empty;
         when JSON_Object_Type =>
            return Val.Data.Obj_Value.Is_Empty;
         when others =>
            return False;
      end case;
   end Is_Empty;

   ------------
   -- Length --
   ------------

   function Length (Val : JSON_Value) return Natural is
   begin
      case Val.Kind is
         when JSON_Array_Type =>
            return Natural (Val.Data.Arr_Value.Vals.Length);
         when JSON_Object_Type =>
            return Natural (Val.Data.Obj_Value.Length);
         when others =>
            return 0;
      end case;
   end Length;

   -----------
   -- Clone --
   -----------

   function Clone (Val : JSON_Value) return JSON_Value is
   begin
      case Val.Kind is
         when JSON_Null_Type =>
            return JSON_Null;
         when JSON_Boolean_Type =>
            return Create (Val.Data.Bool_Value);
         when JSON_Int_Type =>
            return Create (Val.Data.Int_Value);
         when JSON_Float_Type =>
            return Create (Val.Data.Flt_Value);
         when JSON_String_Type =>
            return Create (Val.Data.Str_Value);
         when JSON_Array_Type =>
            declare
               Res : constant JSON_Value := Create (Empty_Array);
            begin
               Res.Data.Arr_Value.Vals.Reserve_Capacity
                 (Val.Data.Arr_Value.Vals.Length);
               for Elem of Val.Data.Arr_Value.Vals loop
                  Res.Data.Arr_Value.Vals.Append (Clone (Elem));
               end loop;
               return Res;
            end;
         when JSON_Object_Type =>
            declare
               Obj : constant JSON_Value := Create_Object;
            begin
               Obj.Data.Obj_Value.Reserve_Capacity (Val.Data.Obj_Value.Length);
               for F of Val.Data.Obj_Value loop
                  Obj.Set_Field (To_String (F.Key), Clone (F.Val));
               end loop;
               return Obj;
            end;
      end case;
   end Clone;

   ------------
   -- Create --
   ------------

   function Create return JSON_Value is
   begin
      return JSON_Null;
   end Create;

   function Create (Val : Boolean) return JSON_Value is
   begin
      return
        (Ada.Finalization.Controlled with
         Data => new JSON_Value_Record'
           (Kind       => JSON_Boolean_Type,
            Ref_Count  => 1,
            Bool_Value => Val));
   end Create;

   function Create (Val : Integer) return JSON_Value is
   begin
      return Create (Int_64 (Val));
   end Create;

   function Create (Val : Long_Long_Integer) return JSON_Value is
   begin
      return Create (Int_64 (Val));
   end Create;

   function Create (Val : Int_64) return JSON_Value is
   begin
      return
        (Ada.Finalization.Controlled with
         Data => new JSON_Value_Record'
           (Kind      => JSON_Int_Type,
            Ref_Count => 1,
            Int_Value => Val));
   end Create;

   function Create (Val : Float) return JSON_Value is
   begin
      return Create (Long_Float (Val));
   end Create;

   function Create (Val : Long_Float) return JSON_Value is
   begin
      return
        (Ada.Finalization.Controlled with
         Data => new JSON_Value_Record'
           (Kind      => JSON_Float_Type,
            Ref_Count => 1,
            Flt_Value => Val));
   end Create;

   function Create (Val : UTF8_String) return JSON_Value is
   begin
      return Create (To_Unbounded_String (Val));
   end Create;

   function Create (Val : UTF8_Unbounded_String) return JSON_Value is
   begin
      return
        (Ada.Finalization.Controlled with
         Data => new JSON_Value_Record'
           (Kind      => JSON_String_Type,
            Ref_Count => 1,
            Str_Value => Val));
   end Create;

   function Create (Val : JSON_Array) return JSON_Value is
   begin
      return
        (Ada.Finalization.Controlled with
         Data => new JSON_Value_Record'
           (Kind      => JSON_Array_Type,
            Ref_Count => 1,
            Arr_Value => Val));
   end Create;

   -------------------
   -- Create_Object --
   -------------------

   function Create_Object return JSON_Value is
   begin
      return
        (Ada.Finalization.Controlled with
         Data => new JSON_Value_Record'
           (Kind      => JSON_Object_Type,
            Ref_Count => 1,
            Obj_Value => Field_Vectors.Empty_Vector,
            Obj_Index => Field_Index_Maps.Empty_Map));
   end Create_Object;

   ---------
   -- Get --
   ---------

   function Get (Val : JSON_Value) return Boolean is
   begin
      return Val.Data.Bool_Value;
   end Get;

   function Get (Val : JSON_Value) return Integer is
   begin
      if Val.Data.Int_Value < Int_64 (Integer'First)
        or else Val.Data.Int_Value > Int_64 (Integer'Last)
      then
         raise Constraint_Error with "JSON integer out of Integer range";
      end if;
      return Integer (Val.Data.Int_Value);
   end Get;

   function Get (Val : JSON_Value) return Long_Long_Integer is
   begin
      return Long_Long_Integer (Val.Data.Int_Value);
   end Get;

   function Get (Val : JSON_Value) return Int_64 is
   begin
      return Val.Data.Int_Value;
   end Get;

   function Get_Int_64 (Val : JSON_Value) return Int_64 is
   begin
      return Val.Data.Int_Value;
   end Get_Int_64;

   function Get (Val : JSON_Value) return Float is
   begin
      return Float (Get_Long_Float (Val));
   end Get;

   function Get (Val : JSON_Value) return Long_Float is
   begin
      return Get_Long_Float (Val);
   end Get;

   function Get_Long_Float (Val : JSON_Value) return Long_Float is
   begin
      if Val.Data.Kind = JSON_Int_Type then
         return Long_Float (Val.Data.Int_Value);
      else
         return Val.Data.Flt_Value;
      end if;
   end Get_Long_Float;

   function Get (Val : JSON_Value) return UTF8_String is
   begin
      return To_String (Val.Data.Str_Value);
   end Get;

   function Get (Val : JSON_Value) return UTF8_Unbounded_String is
   begin
      return Val.Data.Str_Value;
   end Get;

   function Get (Val : JSON_Value) return JSON_Array is
   begin
      return Val.Data.Arr_Value;
   end Get;

   ---------------
   -- Has_Field --
   ---------------

   function Has_Field
     (Val : JSON_Value; Field : UTF8_String) return Boolean
   is
   begin
      if Val.Kind /= JSON_Object_Type then
         return False;
      end if;
      return Find_Field_Index (Val.Data, Field) /= 0;
   end Has_Field;

   ---------
   -- Get --
   ---------

   function Get
     (Val : JSON_Value; Field : UTF8_String) return JSON_Value
   is
      Idx : constant Natural := Find_Field_Index (Val.Data, Field);
   begin
      if Idx = 0 then
         return JSON_Null;
      end if;
      return Val.Data.Obj_Value.Constant_Reference (Idx).Val;
   end Get;

   function Get
     (Val : JSON_Value; Field : UTF8_String) return Boolean
   is
      Idx : constant Natural := Find_Field_Index (Val.Data, Field);
   begin
      if Idx = 0 then
         return JSON_Null.Get;
      end if;
      return Val.Data.Obj_Value.Constant_Reference (Idx).Val.Get;
   end Get;

   function Get
     (Val : JSON_Value; Field : UTF8_String) return Integer
   is
      Idx : constant Natural := Find_Field_Index (Val.Data, Field);
   begin
      if Idx = 0 then
         return JSON_Null.Get;
      end if;
      return Val.Data.Obj_Value.Constant_Reference (Idx).Val.Get;
   end Get;

   function Get
     (Val : JSON_Value; Field : UTF8_String) return Long_Long_Integer
   is
      Idx : constant Natural := Find_Field_Index (Val.Data, Field);
   begin
      if Idx = 0 then
         return JSON_Null.Get;
      end if;
      return Val.Data.Obj_Value.Constant_Reference (Idx).Val.Get;
   end Get;

   function Get
     (Val : JSON_Value; Field : UTF8_String) return Int_64
   is
      Idx : constant Natural := Find_Field_Index (Val.Data, Field);
   begin
      if Idx = 0 then
         return JSON_Null.Get_Int_64;
      end if;
      return Val.Data.Obj_Value.Constant_Reference (Idx).Val.Get_Int_64;
   end Get;

   function Get
     (Val : JSON_Value; Field : UTF8_String) return Float
   is
      Idx : constant Natural := Find_Field_Index (Val.Data, Field);
   begin
      if Idx = 0 then
         return JSON_Null.Get;
      end if;
      return Val.Data.Obj_Value.Constant_Reference (Idx).Val.Get;
   end Get;

   function Get
     (Val : JSON_Value; Field : UTF8_String) return Long_Float
   is
      Idx : constant Natural := Find_Field_Index (Val.Data, Field);
   begin
      if Idx = 0 then
         return JSON_Null.Get_Long_Float;
      end if;
      return Val.Data.Obj_Value.Constant_Reference (Idx).Val.Get_Long_Float;
   end Get;

   function Get
     (Val : JSON_Value; Field : UTF8_String) return UTF8_String
   is
      Idx : constant Natural := Find_Field_Index (Val.Data, Field);
   begin
      if Idx = 0 then
         return JSON_Null.Get;
      end if;
      return Val.Data.Obj_Value.Constant_Reference (Idx).Val.Get;
   end Get;

   function Get
     (Val : JSON_Value; Field : UTF8_String) return UTF8_Unbounded_String
   is
      Idx : constant Natural := Find_Field_Index (Val.Data, Field);
   begin
      if Idx = 0 then
         return JSON_Null.Get;
      end if;
      return Val.Data.Obj_Value.Constant_Reference (Idx).Val.Get;
   end Get;

   function Get
     (Val : JSON_Value; Field : UTF8_String) return JSON_Array
   is
      Idx : constant Natural := Find_Field_Index (Val.Data, Field);
   begin
      if Idx = 0 then
         return JSON_Null.Get;
      end if;
      return Val.Data.Obj_Value.Constant_Reference (Idx).Val.Get;
   end Get;

   ---------------
   -- Set_Field --
   ---------------

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : JSON_Value)
   is
      Idx        : constant Natural :=
        Find_Field_Index (Val.Data, Field_Name);
      Entry_Item : constant Object_Field :=
        (Key => To_Unbounded_String (Field_Name),
         Val => Field);
   begin
      if Idx = 0 then
         Val.Data.Obj_Value.Append (Entry_Item);
         declare
            New_Idx : constant Positive :=
              Natural (Val.Data.Obj_Value.Length);
         begin
            if not Val.Data.Obj_Index.Is_Empty then
               Val.Data.Obj_Index.Insert (Field_Name, New_Idx);
            elsif New_Idx > Index_Threshold then
               Val.Data.Obj_Index.Reserve_Capacity (64);
               for I in 1 .. New_Idx loop
                  Val.Data.Obj_Index.Insert
                    (To_String (Val.Data.Obj_Value.Constant_Reference (I).Key),
                     I);
               end loop;
            end if;
         end;
      else
         Val.Data.Obj_Value.Replace_Element (Idx, Entry_Item);
      end if;
   end Set_Field;

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : Boolean) is
   begin
      Set_Field (Val, Field_Name, Create (Field));
   end Set_Field;

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : Integer) is
   begin
      Set_Field (Val, Field_Name, Create (Field));
   end Set_Field;

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : Long_Long_Integer) is
   begin
      Set_Field (Val, Field_Name, Create (Field));
   end Set_Field;

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : Int_64) is
   begin
      Set_Field (Val, Field_Name, Create (Field));
   end Set_Field;

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : Float) is
   begin
      Set_Field (Val, Field_Name, Create (Field));
   end Set_Field;

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : Long_Float) is
   begin
      Set_Field (Val, Field_Name, Create (Field));
   end Set_Field;

   procedure Set_Field_Long_Float
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : Long_Float) is
   begin
      Set_Field (Val, Field_Name, Create (Field));
   end Set_Field_Long_Float;

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : UTF8_String) is
   begin
      Set_Field (Val, Field_Name, Create (Field));
   end Set_Field;

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : UTF8_Unbounded_String) is
   begin
      Set_Field (Val, Field_Name, Create (Field));
   end Set_Field;

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : JSON_Array) is
   begin
      Set_Field (Val, Field_Name, Create (Field));
   end Set_Field;

   ----------------------------
   -- Set_Field_If_Not_Empty --
   ----------------------------

   procedure Set_Field_If_Not_Empty
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : UTF8_String) is
   begin
      if Field'Length > 0 then
         Set_Field (Val, Field_Name, Field);
      end if;
   end Set_Field_If_Not_Empty;

   procedure Set_Field_If_Not_Empty
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : UTF8_Unbounded_String) is
   begin
      if Length (Field) > 0 then
         Set_Field (Val, Field_Name, Field);
      end if;
   end Set_Field_If_Not_Empty;

   procedure Set_Field_If_Not_Empty
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : JSON_Array) is
   begin
      if not Is_Empty (Field) then
         Set_Field (Val, Field_Name, Field);
      end if;
   end Set_Field_If_Not_Empty;

   -----------------
   -- Unset_Field --
   -----------------

   procedure Unset_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String)
   is
      Idx : constant Natural := Find_Field_Index (Val.Data, Field_Name);
   begin
      if Idx /= 0 then
         Val.Data.Obj_Value.Delete (Idx);
         if not Val.Data.Obj_Index.Is_Empty then
            Val.Data.Obj_Index.Delete (Field_Name);
            for I in Idx .. Natural (Val.Data.Obj_Value.Length) loop
               Val.Data.Obj_Index.Replace
                 (To_String (Val.Data.Obj_Value.Constant_Reference (I).Key), I);
            end loop;
         end if;
      end if;
   end Unset_Field;

   -----------
   -- Clear --
   -----------

   procedure Clear (Val : JSON_Value) is
   begin
      if Val.Data.Kind = JSON_Array_Type then
         Val.Data.Arr_Value.Vals.Clear;
      elsif Val.Data.Kind = JSON_Object_Type then
         Val.Data.Obj_Value.Clear;
         Val.Data.Obj_Index.Clear;
      end if;
   end Clear;

   ------------
   -- Append --
   ------------

   procedure Append (Val : JSON_Value; Item : JSON_Value) is
   begin
      Val.Data.Arr_Value.Vals.Append (Item);
   end Append;

   --------------
   -- Is_Empty --
   --------------

   function Is_Empty (Arr : JSON_Array) return Boolean is
   begin
      return Arr.Vals.Is_Empty;
   end Is_Empty;

   ------------
   -- Length --
   ------------

   function Length (Arr : JSON_Array) return Natural is
   begin
      return Natural (Arr.Vals.Length);
   end Length;

   ---------
   -- Get --
   ---------

   function Get (Arr : JSON_Array; Index : Positive) return JSON_Value is
   begin
      return Arr.Vals.Element (Index);
   end Get;

   -------------------
   -- Array_Element --
   -------------------

   function Array_Element
     (Arr : JSON_Array; Index : Positive) return JSON_Value is
   begin
      return Arr.Vals.Element (Index);
   end Array_Element;

   -----------------
   -- Array_First --
   -----------------

   function Array_First (Arr : JSON_Array) return Positive is
      pragma Unreferenced (Arr);
   begin
      return 1;
   end Array_First;

   -----------------------
   -- Array_Has_Element --
   -----------------------

   function Array_Has_Element
     (Arr : JSON_Array; Index : Positive) return Boolean is
   begin
      return Index <= Length (Arr);
   end Array_Has_Element;

   ----------------
   -- Array_Next --
   ----------------

   function Array_Next
     (Arr : JSON_Array; Index : Positive) return Positive
   is
      pragma Unreferenced (Arr);
   begin
      return Index + 1;
   end Array_Next;

   -----------------
   -- Set_Element --
   -----------------

   procedure Set_Element
     (Arr : in out JSON_Array; Index : Positive; Item : JSON_Value) is
   begin
      Arr.Vals.Replace_Element (Index, Item);
   end Set_Element;

   ------------
   -- Append --
   ------------

   procedure Append (Arr : in out JSON_Array; Val : JSON_Value) is
   begin
      Arr.Vals.Append (Val);
   end Append;

   -------------
   -- Prepend --
   -------------

   procedure Prepend (Arr : in out JSON_Array; Val : JSON_Value) is
   begin
      Arr.Vals.Prepend (Val);
   end Prepend;

   -----------
   -- Clear --
   -----------

   procedure Clear (Arr : in out JSON_Array) is
   begin
      Arr.Vals.Clear;
   end Clear;

   ----------
   -- Sort --
   ----------

   procedure Sort
     (Arr  : in out JSON_Array;
      Less : access function (Left, Right : JSON_Value) return Boolean)
   is
      function Compare (Left, Right : JSON_Value) return Boolean is
      begin
         return Less (Left, Right);
      end Compare;

      package Sorter is new Val_Vectors.Generic_Sorting ("<" => Compare);
   begin
      Sorter.Sort (Arr.Vals);
   end Sort;

   ---------
   -- "&" --
   ---------

   function "&" (Left, Right : JSON_Array) return JSON_Array is
      use type Val_Vectors.Vector;
   begin
      return (Vals => Left.Vals & Right.Vals);
   end "&";

   function "&" (Left : JSON_Array; Right : JSON_Value) return JSON_Array is
      Res : JSON_Array := Left;
   begin
      Append (Res, Right);
      return Res;
   end "&";

   ---------------------
   -- Map_JSON_Object --
   ---------------------

   procedure Map_JSON_Object
     (Val : JSON_Value;
      CB  : access procedure (Name : UTF8_String; Value : JSON_Value)) is
   begin
      for I in 1 .. Natural (Val.Data.Obj_Value.Length) loop
         declare
            F : constant Object_Field := Val.Data.Obj_Value.Element (I);
         begin
            CB (To_String (F.Key), F.Val);
         end;
      end loop;
   end Map_JSON_Object;

   -------------------------
   -- Gen_Map_JSON_Object --
   -------------------------

   procedure Gen_Map_JSON_Object
     (Val         : JSON_Value;
      User_Object : in out Mapped) is
   begin
      for I in 1 .. Natural (Val.Data.Obj_Value.Length) loop
         declare
            F : constant Object_Field := Val.Data.Obj_Value.Element (I);
         begin
            CB (User_Object, To_String (F.Key), F.Val);
         end;
      end loop;
   end Gen_Map_JSON_Object;

   ----------
   -- Sort --
   ----------

   procedure Sort
     (Val  : in out JSON_Value;
      Less : access function (Left, Right : JSON_Value) return Boolean) is
   begin
      Sort (Val.Data.Arr_Value, Less);
   end Sort;

   -----------------
   -- Sort_Fields --
   -----------------

   procedure Sort_Fields (Val : JSON_Value) is
      function Compare_Fields (Left, Right : Object_Field) return Boolean is
      begin
         return Left.Key < Right.Key;
      end Compare_Fields;

      package Field_Sorter is new Field_Vectors.Generic_Sorting
        ("<" => Compare_Fields);
   begin
      Field_Sorter.Sort (Val.Data.Obj_Value);
      if not Val.Data.Obj_Index.Is_Empty then
         Val.Data.Obj_Index.Clear;
         for I in 1 .. Natural (Val.Data.Obj_Value.Length) loop
            Val.Data.Obj_Index.Insert
              (To_String (Val.Data.Obj_Value.Constant_Reference (I).Key), I);
         end loop;
      end if;
   end Sort_Fields;

   ----------
   -- Read --
   ----------

   function Read
     (Strm     : UTF8_String;
      Filename : String := "<data>") return JSON_Value
   is
      Res : constant Read_Result := Ada_JSON.Parser.Parse (Strm);
   begin
      if not Res.Success then
         raise Invalid_JSON_Stream
           with Filename & ":" & Format_Parsing_Error (Res.Error);
      end if;
      return Res.Value;
   end Read;

   function Read
     (Strm     : UTF8_Unbounded_String;
      Filename : String := "<data>") return JSON_Value is
   begin
      return Read (To_String (Strm), Filename);
   end Read;

   function Read (Strm : UTF8_String) return Read_Result is
   begin
      return Ada_JSON.Parser.Parse (Strm);
   end Read;

   function Read (Strm : UTF8_Unbounded_String) return Read_Result is
   begin
      return Ada_JSON.Parser.Parse (To_String (Strm));
   end Read;

   function Read_File (Filename : String) return Read_Result is
      package SIO renames Ada.Streams.Stream_IO;
      use type SIO.Count;
      File : SIO.File_Type;
   begin
      SIO.Open (File, SIO.In_File, Filename);
      declare
         File_Size : constant SIO.Count := SIO.Size (File);
      begin
         if File_Size = 0 then
            SIO.Close (File);
            return Ada_JSON.Parser.Parse ("");
         end if;

         declare
            Buf : String (1 .. Natural (File_Size));
         begin
            String'Read (SIO.Stream (File), Buf);
            SIO.Close (File);
            return Ada_JSON.Parser.Parse (Buf);
         end;
      end;
   exception
      when E : others =>
         if SIO.Is_Open (File) then
            SIO.Close (File);
         end if;
         return
           (Success => False,
            Error   =>
              (Line    => 0,
               Column  => 0,
               Message =>
                 To_Unbounded_String
                   (Ada.Exceptions.Exception_Message (E))));
   end Read_File;

   -----------
   -- Write --
   -----------

   function Write
     (Item    : JSON_Value;
      Compact : Boolean := True) return UTF8_String
   is
   begin
      return To_String (Ada_JSON.Serializer.Serialize (Item, Compact));
   end Write;

   function Write
     (Item    : JSON_Value;
      Compact : Boolean := True) return UTF8_Unbounded_String
   is
   begin
      return Ada_JSON.Serializer.Serialize (Item, Compact);
   end Write;

end Ada_JSON;
