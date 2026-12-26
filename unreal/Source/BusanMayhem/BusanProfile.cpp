#include "BusanCity.h"
#include "Kismet/GameplayStatics.h"
#include "Misc/FileHelper.h"

UBusanProgress* ABusanCity::LoadProfile(UBusanProgress* Existing,const FString& Original,TOptional<bool>& Window)
{
    Window.Reset();
    if (Existing) return Existing;
    auto* P=CastChecked<UBusanProgress>(UGameplayStatics::CreateSaveGameObject(UBusanProgress::StaticClass()));
    TArray<FString> Lines;
    if (Original.IsEmpty() || !FFileHelper::LoadFileToStringArray(Lines,*Original)) return P;
    double Flown=0,Walked=0; TSet<FString> Contacts;
    bool Play=false;
    for (FString Line:Lines)
    {
        Line.TrimStartAndEndInline();
        if (Line.StartsWith(TEXT("["))) { Play=Line==TEXT("[play]"); continue; }
        FString Key,Value;
        if (!Play || !Line.Split(TEXT("="),&Key,&Value)) continue;
        Key.TrimStartAndEndInline(); Value.TrimStartAndEndInline();
        if (Key==TEXT("quests") && Value.RemoveFromStart(TEXT("PackedInt32Array(")) && Value.RemoveFromEnd(TEXT(")")))
        {
            TArray<FString> Tokens; Value.ParseIntoArray(Tokens,TEXT(","),false);
            if (Tokens.Num()!=4) continue;
            TArray<int32> Parsed;
            for (auto& T:Tokens)
            {
                T.TrimStartAndEndInline(); int32 Bits;
                if (!T.IsNumeric() || !LexTryParseString(Bits,*T)) break;
                Parsed.Add(Bits);
            }
            if (Parsed.Num()==4) P->Quests=MoveTemp(Parsed);
        }
        else if (Key==TEXT("contacts") && Value.RemoveFromStart(TEXT("PackedStringArray(")) && Value.RemoveFromEnd(TEXT(")")))
        {
            TArray<FString> Names; Value.ParseIntoArray(Names,TEXT(","));
            for (auto& S:Names)
            {
                S.TrimStartAndEndInline();
                if (!S.StartsWith(TEXT("\"")) || !S.EndsWith(TEXT("\""))) continue;
                S=S.TrimQuotes(); if (!S.IsEmpty()) Contacts.Add(S);
            }
        }
        else if (Value==TEXT("true") || Value==TEXT("false"))
        {
            const bool B=Value==TEXT("true");
            if (Key==TEXT("third_person")) P->ThirdPerson=B;
            else if (Key==TEXT("minimap")) P->Minimap=B;
            else if (Key==TEXT("shake")) P->Shake=B;
            else if (Key==TEXT("fullscreen")) Window=B;
        }
        else if (Value.IsNumeric())
        {
            double Number; if (!LexTryParseString(Number,*Value) || !FMath::IsFinite(Number)) continue;
            if (Key==TEXT("flown")) Flown=Number;
            else if (Key==TEXT("walked")) Walked=Number;
            else if (Key==TEXT("sensitivity")) P->Sensitivity=FMath::Clamp(Number,.2,2.);
            else if (!Value.Contains(TEXT(".")))
            {
                if (Key==TEXT("hour")) P->Hour=int(FMath::Clamp(Number,0.,2.));
                else if (Key==TEXT("quality")) P->Graphics=int(FMath::Clamp(Number,0.,2.));
                else if (Key==TEXT("volume")) P->Volume=int(FMath::Clamp(Number,0.,100.));
                else if (Key==TEXT("best")) P->Best=int(FMath::Clamp(Number,0.,double(MAX_int32)));
            }
        }
    }
    if (P->Quests.Num()!=4)
    {
        P->Quests.Init(-1,4);
        if (Flown>=1000) P->Quests[0]=16;
        if (Walked>=150) P->Quests[3]=16;
        if (!Contacts.IsEmpty()) P->Quests[1]=16;
        if (Contacts.Num()>=3 && Flown>=1000 && Walked>=150) P->Quests[2]=16;
    }
    return P;
}
