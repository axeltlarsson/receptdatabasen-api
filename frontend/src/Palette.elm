module Palette exposing (..)

import Element exposing (rgb255)
import Element.Background as Background
import Element.Border as Border
import Element.Font as Font
import Html.Attributes


{-| The most important thing to do on a page, and links
-}
action : Element.Color
action =
    rgb255 11 125 115


{-| Errors, and what can't be undone
-}
danger : Element.Color
danger =
    rgb255 185 39 76


{-| Behind tags and notices
-}
tint : Element.Color
tint =
    rgb255 251 239 246


nearBlack : Element.Color
nearBlack =
    rgb255 26 17 16


grey : Element.Color
grey =
    rgb255 104 92 93


lightGrey : Element.Color
lightGrey =
    rgb255 220 220 220


white : Element.Color
white =
    rgb255 255 255 255


black : Element.Color
black =
    rgb255 0 0 0



{--
  - Typography
  --}


small : Int
small =
    10


normal : Int
normal =
    20


medium : Int
medium =
    24


large : Int
large =
    28


xLarge : Int
xLarge =
    42


xxLarge : Int
xxLarge =
    48


textShadow : Element.Attribute msg
textShadow =
    Font.shadow { offset = ( 0, 1 ), blur = 1, color = black }


button : Element.Color -> List (Element.Attribute msg)
button color =
    Background.color color :: Border.color color :: Font.color white :: buttonShape


{-| For what isn't the most important thing to do
-}
quietButton : Element.Color -> List (Element.Attribute msg)
quietButton color =
    Border.color lightGrey :: Font.color color :: Element.mouseOver [ Border.color color ] :: buttonShape


buttonShape : List (Element.Attribute msg)
buttonShape =
    [ Border.width 1, Border.rounded 6, Element.paddingXY 16 12, Font.regular ]


{-| For titles: lines of about equal length, and a word that's too long, such as a web address, breaks instead of
widening the page
-}
wrapTitle : List (Element.Attribute msg)
wrapTitle =
    [ Element.htmlAttribute <| Html.Attributes.style "text-wrap" "balance"
    , Element.htmlAttribute <| Html.Attributes.style "overflow-wrap" "anywhere"
    ]


edges =
    { top = 0
    , right = 0
    , bottom = 0
    , left = 0
    }



{--
  - Card shadow
  - https://codepen.io/sdthornton/pen/wBZdXq
  --}


cardShadow1 : Element.Attribute msg
cardShadow1 =
    Border.shadow
        { offset = ( 0, 3 )
        , size = 0
        , blur = 6
        , color = Element.rgba 0 0 0 0.16
        }


cardShadow2 : Element.Attribute msg
cardShadow2 =
    Border.shadow
        { offset = ( 0, 3 )
        , size = 0
        , blur = 6
        , color = Element.rgba 0 0 0 0.23
        }
