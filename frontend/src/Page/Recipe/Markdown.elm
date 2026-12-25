module Page.Recipe.Markdown exposing (linesToList, onlyListAndHeading, parsingErrors, renderWithMapping, renderWithTaskList, stepsToList)

import Dict exposing (Dict)
import Element
    exposing
        ( Element
        , alignRight
        , alignTop
        , column
        , el
        , fill
        , height
        , htmlAttribute
        , paddingEach
        , paragraph
        , row
        , spacing
        , spacingXY
        , text
        , width
        )
import Element.Background as Background
import Element.Border as Border
import Element.Font as Font
import Element.Input as Input
import Element.Region as Region
import FeatherIcons
import Html
import Html.Attributes exposing (attribute, class, src)
import Markdown.Block as Block exposing (Block, ListItem(..), Task(..), extractInlineText)
import Markdown.Html
import Markdown.Parser
import Markdown.Renderer
import Palette exposing (edges)
import Recipe.IngredientsParser exposing (parseIngredients)
import Url


{-| render markdown to elm-ui - treating all lists as task lists, and plain text as a list with one step per line
-}
renderWithTaskList : String -> Dict Int Bool -> (Int -> Bool -> msg) -> Result String (List (Element msg))
renderWithTaskList =
    stepsToList >> render allListsAsTaskList


{-| Without the indentation, since Markdown takes indented text for code, which isn't shown
-}
stepsToList : String -> String
stepsToList markdown =
    let
        text =
            String.lines markdown |> List.map String.trimLeft |> String.join "\n"
    in
    if List.isEmpty (parseIngredients text) then
        linesToList text

    else
        text


{-| render after first applying a mapping function over the list items in the markdown
-}
renderWithMapping : String -> (String -> String) -> (Int -> Bool -> msg) -> Result String (List (Element msg))
renderWithMapping markdown mapper =
    render (mapListItems mapper) markdown Dict.empty


render : (List Block -> List Block) -> String -> Dict Int Bool -> (Int -> Bool -> msg) -> Result String (List (Element msg))
render change markdown checkboxStatus clickedCheckbox =
    Markdown.Parser.parse markdown
        |> Result.mapError (List.map Markdown.Parser.deadEndToString >> String.join "\n")
        |> Result.map (change >> List.indexedMap (\i block -> ( block, i )))
        |> Result.andThen
            (Markdown.Renderer.renderWithMeta
                (\blockIndex -> { renderer | unorderedList = unorderedList blockIndex checkboxStatus clickedCheckbox })
            )


{-| Turn all lists into task lists - useful so that people don't have to write the fiddly markdown for that
-}
allListsAsTaskList : List Block -> List Block
allListsAsTaskList =
    List.map
        (Block.walk
            (\block ->
                case block of
                    Block.UnorderedList _ listItems ->
                        Block.UnorderedList Block.Tight
                            (List.map
                                (\listItem ->
                                    case listItem of
                                        ListItem NoTask children ->
                                            ListItem IncompleteTask children

                                        item ->
                                            item
                                )
                                listItems
                            )

                    Block.OrderedList _ start items ->
                        Block.UnorderedList Block.Tight
                            (List.indexedMap
                                (\i item -> ListItem IncompleteTask (Block.Paragraph [ Block.Text (String.fromInt (start + i) ++ ". ") ] :: item))
                                items
                            )

                    _ ->
                        block
            )
        )


mapListItems : (String -> String) -> List Block -> List Block
mapListItems mappingFun =
    let
        mapText block =
            case block of
                Block.Paragraph inlines ->
                    Block.Paragraph [ Block.Text (mappingFun (extractInlineText inlines)) ]

                _ ->
                    block
    in
    List.map
        (Block.walk
            (\block ->
                case block of
                    Block.UnorderedList _ listItems ->
                        Block.UnorderedList Block.Tight
                            (List.map (\(ListItem task children) -> ListItem task (List.map mapText children)) listItems)

                    _ ->
                        block
            )
        )


parsingErrors : String -> Maybe String
parsingErrors markdown =
    let
        astResult =
            Markdown.Parser.parse markdown
    in
    case astResult of
        Ok _ ->
            Nothing

        Err errors ->
            errors |> List.map Markdown.Parser.deadEndToString |> String.join "\n" |> Just


{-| Plain text as a list with an item for each line. A line that ends with a colon becomes a heading
-}
linesToList : String -> String
linesToList =
    let
        toItem line =
            if line == "" || List.any (\start -> String.startsWith start line) [ "#", "- ", "*", "+", "<" ] then
                line

            else if List.any (\start -> String.startsWith start line) [ "-", "–", "•" ] then
                "- " ++ String.trimLeft (String.dropLeft 1 line)

            else if String.endsWith ":" line then
                "## " ++ String.dropRight 1 line

            else
                "- " ++ line
    in
    String.lines >> List.map (String.trim >> toItem) >> String.join "\n"


onlyListAndHeading : String -> Bool
onlyListAndHeading =
    let
        allowed block =
            case block of
                Block.Heading _ _ ->
                    True

                Block.UnorderedList _ _ ->
                    True

                _ ->
                    False
    in
    Markdown.Parser.parse >> Result.map (List.all allowed) >> Result.withDefault False


overflowWrap : Element.Attribute msg
overflowWrap =
    Element.htmlAttribute <| Html.Attributes.style "overflow-wrap" "anywhere"


renderer : Markdown.Renderer.Renderer (Element msg)
renderer =
    { heading = heading
    , paragraph = paragraph [ overflowWrap, spacing 10 ]
    , thematicBreak = Element.none
    , text = \t -> paragraph [ overflowWrap ] [ text t ]
    , strong = paragraph [ Font.bold ]
    , emphasis = paragraph [ Font.italic ]
    , strikethrough = paragraph [ Font.strike ]
    , codeSpan = text
    , link =
        \{ destination } body ->
            Element.newTabLink
                [ Element.htmlAttribute (Html.Attributes.style "display" "inline-flex") ]
                { url = destination
                , label =
                    Element.paragraph
                        [ Font.color Palette.action
                        ]
                        body
                }
    , hardLineBreak = Html.br [] [] |> Element.html
    , image = \image -> Element.image [ width fill ] { src = image.src, description = image.alt }
    , blockQuote =
        \children ->
            Element.column
                [ Border.widthEach { top = 0, right = 0, bottom = 0, left = 10 }
                , Element.padding 10
                , Border.color (Element.rgb255 145 145 145)
                , Background.color (Element.rgb255 245 245 245)
                ]
                children
    , unorderedList = \_ -> Element.none -- not used, renderWithMeta provides the indexes to lists
    , orderedList = orderedList
    , codeBlock = \_ -> Element.none
    , html =
        Markdown.Html.oneOf [ youtube, instagram ]
    , table = column []
    , tableHeader = column []
    , tableBody = column []
    , tableRow = row []
    , tableHeaderCell = \_ children -> paragraph [] children
    , tableCell = \_ children -> paragraph [] children
    }


youtube : Markdown.Html.Renderer (a -> Element msg)
youtube =
    Markdown.Html.tag "youtube"
        (\url _ _ ->
            el
                [ htmlAttribute (Html.Attributes.class "iframe-container")
                , width fill
                , height fill
                ]
                (Element.html <|
                    Html.iframe
                        [ Html.Attributes.src url
                        , Html.Attributes.width 560
                        , Html.Attributes.height 315
                        , Html.Attributes.attribute "frameborder" "0"
                        , Html.Attributes.attribute "allow" "autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture"
                        , Html.Attributes.attribute "allowfullscreen" ""
                        , Html.Attributes.attribute "style" "width: 100%; height: 100%;"
                        ]
                        []
                )
        )
        |> Markdown.Html.withAttribute "url"
        |> Markdown.Html.withAttribute "thumb"


instagram : Markdown.Html.Renderer (a -> Element msg)
instagram =
    let
        embedUrl instagramUrl =
            -- https://www.instagram.com/p/CnO1W0TMNRu/?igshid=MDJmNzVkMjY%3D ->
            -- https://www.instagram.com/p/CnO1W0TMNRu/embed
            instagramUrl
                |> Url.fromString
                |> Maybe.map .path
                |> Maybe.map (String.split "/")
                -- ["", "reel", "<id>", ""]
                |> Maybe.map (List.drop 2)
                |> Maybe.andThen List.head
                |> Maybe.map (\x -> "https://instagram.com/p/" ++ x ++ "/embed")
                |> Maybe.withDefault (instagramUrl ++ "/embed")
    in
    Markdown.Html.tag "instagram"
        (\url _ ->
            Html.iframe
                [ src (embedUrl url)
                , Html.Attributes.width 450
                , Html.Attributes.height 650
                , Html.Attributes.attribute "style" "width: 100%; height: 100%;"
                , attribute "frameborder" "0"
                , attribute "scrolling" "no"
                , attribute "allowTransparency" "true"
                , attribute "style" "border: 1px solid red;"
                ]
                []
                |> Element.html
                |> el
                    [ spacing 10
                    , htmlAttribute (class "iframe-container-instagram")
                    , width fill
                    , height fill
                    ]
        )
        |> Markdown.Html.withAttribute "url"


heading : { level : Block.HeadingLevel, rawText : String, children : List (Element msg) } -> Element msg
heading { level, children } =
    paragraph
        [ Font.size
            (case level of
                Block.H1 ->
                    Palette.large

                Block.H2 ->
                    Palette.medium

                _ ->
                    Palette.normal
            )
        , Font.regular

        -- the recipe's title is level 1
        , Region.heading (Block.headingLevelToInt level + 1)
        , paddingEach { edges | bottom = 15, top = 15 }
        ]
        children


unorderedList : Int -> Dict Int Bool -> (Int -> Bool -> msg) -> List (ListItem (Element msg)) -> Element msg
unorderedList blockIndex checkboxStatus clickedCheckbox items =
    let
        circleIcon =
            el [ alignTop ]
                (FeatherIcons.circle |> FeatherIcons.toHtml [] |> Element.html)

        checkIcon =
            el [ alignTop, Font.color Palette.action ]
                (FeatherIcons.check |> FeatherIcons.toHtml [] |> Element.html)

        bullet children =
            row [ width fill, spacingXY 10 0 ]
                [ el [ alignRight, alignTop, width (Element.px 15), Font.size 25, paddingEach { edges | left = 8 } ] (text "•")
                , paragraph [] children
                ]

        taskItem idx children checkedFromStart =
            let
                checked =
                    Dict.get idx checkboxStatus |> Maybe.withDefault checkedFromStart
            in
            Input.checkbox
                [ width fill, spacing 16 ]
                { onChange = clickedCheckbox idx
                , icon =
                    \x ->
                        if x then
                            checkIcon

                        else
                            circleIcon
                , checked = checked
                , label =
                    Input.labelRight
                        [ width fill
                        , if checked then
                            Font.color Palette.lightGrey

                          else
                            Font.color Palette.nearBlack
                        ]
                        (paragraph [] children)
                }
    in
    column [ spacing 15, width fill ]
        (items
            |> List.indexedMap
                (\idx (ListItem task children) ->
                    el [ width fill ]
                        (case task of
                            NoTask ->
                                bullet children

                            IncompleteTask ->
                                taskItem (1000 * blockIndex + idx) children False

                            CompletedTask ->
                                taskItem (1000 * blockIndex + idx) children True
                        )
                )
        )


orderedList : Int -> List (List (Element msg)) -> Element msg
orderedList startingIndex items =
    column [ spacing 15, width fill ]
        (items
            |> List.indexedMap
                (\index children ->
                    row [ width fill, spacingXY 15 0 ]
                        [ row
                            [ alignTop
                            , Font.heavy
                            , width (Element.px 15)
                            , paddingEach { edges | top = 2 }
                            ]
                            [ text (String.fromInt (index + startingIndex) ++ ".") ]
                        , paragraph [] children
                        ]
                )
        )
