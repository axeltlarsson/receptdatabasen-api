module Page.Recipe.Ingredient exposing (scale)

import Regex exposing (Regex)
import Round


{-| Scale the first amount on a line, and those joined to it: "2-3 dl", "1 tsk + 1/2 tsk salt", "4 dl ris, 7,5 dl vatten".
Percentages, and amounts per piece ("à 1,4 kg") or "per person", don't depend on the portions.
-}
scale : Float -> String -> String
scale factor =
    if factor == 1 then
        identity

    else
        Regex.replace amounts
            (.match >> Regex.replace (regex number) (.match >> parse >> (*) factor >> format))


amounts : Regex
amounts =
    let
        -- no "per", "à" or open parenthesis
        before =
            "^(?![^(]*\\bper )\\(?(\\([^\\d)]*\\)|[^\\d½¼¾à(])*"

        joint =
            "[^\\d½¼¾(]*([-–+/,]|\\b(eller|och|plus|or|to))\\s*"
    in
    regex (before ++ number ++ "(" ++ joint ++ number ++ ")*")


{-| "1", "1,5", "1/2", "1 1/2", "½" and "1 ½", but not "15 %" or "50/50"
-}
number : String
number =
    "((\\d+\\s+)?\\d/[2-9]|(\\d+\\s*)?[½¼¾]|\\d+([.,]\\d+)?)(?!\\d|[.,/]\\d|\\s*%)"


regex : String -> Regex
regex =
    Regex.fromStringWith { caseInsensitive = True, multiline = False } >> Maybe.withDefault Regex.never


parse : String -> Float
parse =
    String.replace "," "."
        >> String.replace "½" " 1/2"
        >> String.replace "¼" " 1/4"
        >> String.replace "¾" " 3/4"
        >> String.words
        >> List.map (String.split "/" >> List.filterMap String.toFloat >> List.foldr (/) 1)
        >> List.sum


format : Float -> String
format =
    Round.roundNum 2 >> String.fromFloat >> String.replace "." ","
