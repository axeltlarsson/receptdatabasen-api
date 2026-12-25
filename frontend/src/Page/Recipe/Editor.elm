port module Page.Recipe.Editor exposing (Model, Msg, initEdit, initNew, subscriptions, toSession, update, view)

import Api exposing (ServerError)
import Browser.Dom as Dom
import Element exposing (Element, centerX, column, el, fill, padding, paragraph, spacing, text, width)
import Element.Background as Background
import Element.Border as Border
import Element.Font as Font
import Element.Input as Input
import Element.Region as Region
import Json.Decode as Decode
import Json.Encode as Encode
import Loading
import Page.Recipe.Form as Form
import Palette
import Recipe exposing (Full, Recipe)
import Recipe.Slug as Slug exposing (Slug)
import Route exposing (Route)
import Session exposing (Session)
import Storage
import Task


port editorPortReceiver : (Decode.Value -> msg) -> Sub msg



-- MODEL
-- Every change is kept as a draft in the browser, until the recipe is saved


type alias Model =
    { session : Session

    -- Nothing for a new recipe
    , slug : Maybe Slug
    , status : Status
    }


type Status
    = Loading
    | LoadingFailed ServerError
    | Editing Work
    | Saving Work


type alias Work =
    { form : Form.Model

    -- without the draft
    , original : Form.Model
    , notice : Notice
    , problem : Maybe ServerError
    }


type Notice
    = NoNotice
    | Restored
    | Removed Form.Model


initNew : Session -> ( Model, Cmd Msg )
initNew session =
    open { session = session, slug = Nothing, status = Loading } Form.init
        |> andResetViewport


initEdit : Session -> Slug -> ( Model, Cmd Msg )
initEdit session slug =
    let
        model =
            { session = session, slug = Just slug, status = Loading }
    in
    (case Session.recipe session slug of
        Just recipe ->
            open model (Form.fromRecipe recipe)

        Nothing ->
            ( model, Recipe.fetch slug LoadedRecipe )
    )
        |> andResetViewport


andResetViewport : ( Model, Cmd Msg ) -> ( Model, Cmd Msg )
andResetViewport ( model, cmd ) =
    ( model, Cmd.batch [ cmd, Task.perform (\_ -> SetViewport) (Dom.setViewport 0 0) ] )


route : Model -> Route
route { slug } =
    slug |> Maybe.map Route.EditRecipe |> Maybe.withDefault Route.NewRecipe



-- DRAFTS


open : Model -> Form.Model -> ( Model, Cmd Msg )
open model form =
    ( { model | status = Editing { form = form, original = form, notice = NoNotice, problem = Nothing } }
    , Storage.load (draftName model)
    )


isUnchanged : Work -> Bool
isUnchanged { form, original } =
    let
        toString =
            Form.encodeDraft >> Encode.encode 0
    in
    toString form == toString original


removeDraft : Model -> Cmd Msg
removeDraft model =
    Storage.save ( draftName model, Encode.null )


draftName : Model -> String
draftName model =
    "draft " ++ Route.toString (route model)



-- VIEW


view : Model -> { title : String, stickyContent : Element msg, content : Element Msg }
view model =
    { title =
        model.slug
            |> Maybe.map (\slug -> "Ändra " ++ Slug.toString slug)
            |> Maybe.withDefault "Nytt recept"
    , stickyContent = Element.none
    , content =
        case model.status of
            Loading ->
                Element.html Loading.animation

            LoadingFailed error ->
                Api.viewRetry "Kunde inte hämta receptet" ClickedTryAgain error

            Editing work ->
                viewWork False work

            Saving work ->
                viewWork True work
    }


viewWork : Bool -> Work -> Element Msg
viewWork saving work =
    column [ Region.mainContent, centerX, width (fill |> Element.maximum 700) ]
        [ viewNotice work
        , Element.map FormMsg (Form.view saving work.form)
        , work.problem |> Maybe.map (viewProblem >> el [ width fill, padding 10 ]) |> Maybe.withDefault Element.none
        ]


viewProblem : ServerError -> Element Msg
viewProblem error =
    if Api.httpStatus error == Just 409 then
        paragraph [ Font.color Palette.red, Region.announce ] [ text "Det finns redan ett recept som heter så. Byt titel och spara igen." ]

    else
        Api.viewServerError "Receptet är inte sparat, men utkastet finns kvar" error


viewNotice : Work -> Element Msg
viewNotice work =
    let
        box description action label =
            el [ width fill, padding 10 ] <|
                column [ width fill, spacing 10, padding 10, Border.rounded 2, Background.color Palette.lavenderBlush ]
                    [ paragraph [] [ text description ]
                    , Input.button [ Font.underline, Element.paddingXY 0 10 ] { onPress = Just action, label = text label }
                    ]
    in
    case ( work.notice, isUnchanged work ) of
        ( Restored, False ) ->
            box "Det här är ett utkast som inte är sparat." (SetForm work.original (Removed work.form)) "Ta bort utkastet"

        ( Removed form, True ) ->
            box "Utkastet är borttaget." (SetForm form Restored) "Ångra"

        _ ->
            Element.none



-- UPDATE


type Msg
    = FormMsg Form.Msg
    | PortMsg Decode.Value
    | GotDraft { value : Decode.Value, age : Int }
    | LoadedRecipe (Result ServerError (Recipe Full))
    | ClickedTryAgain
    | SetForm Form.Model Notice
    | Saved (Result ServerError (Recipe Full))
    | SetViewport


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case ( msg, model.status ) of
        ( LoadedRecipe (Ok recipe), Loading ) ->
            open model (Form.fromRecipe recipe)

        ( LoadedRecipe (Err Api.Unauthorized), _ ) ->
            ( model, goToLogin model )

        ( LoadedRecipe (Err error), Loading ) ->
            ( { model | status = LoadingFailed error }, Cmd.none )

        ( ClickedTryAgain, _ ) ->
            model.slug |> Maybe.map (initEdit model.session) |> Maybe.withDefault ( model, Cmd.none )

        ( GotDraft { value }, Editing work ) ->
            case Decode.decodeValue Form.draftDecoder value of
                Ok draft ->
                    ( { model | status = Editing { work | form = draft, notice = Restored } }, Cmd.none )

                Err _ ->
                    ( model, Cmd.none )

        ( FormMsg (Form.SubmitValidForm jsonForm), Editing work ) ->
            ( { model | status = Saving { work | problem = Nothing } }
            , case model.slug of
                Just slug ->
                    Recipe.edit slug jsonForm Saved

                Nothing ->
                    Recipe.create jsonForm Saved
            )

        ( FormMsg (Form.ImageUploadComplete _ (Err Api.Unauthorized)), _ ) ->
            ( model, goToLogin model )

        ( FormMsg subMsg, Editing work ) ->
            updateForm model work subMsg

        ( PortMsg value, Editing work ) ->
            updateForm model work (Form.portMsg value)

        ( SetForm form notice, Editing work ) ->
            keepEditing model { work | form = form, notice = notice, problem = Nothing }

        ( Saved (Ok recipe), Saving _ ) ->
            ( { model | session = Session.addRecipe recipe model.session }
            , Cmd.batch
                [ removeDraft model
                , Route.replaceUrl (Session.navKey model.session) (Route.Recipe (Recipe.slug recipe))
                ]
            )

        ( Saved (Err Api.Unauthorized), Saving _ ) ->
            ( model, goToLogin model )

        ( Saved (Err error), Saving work ) ->
            ( { model | status = Editing { work | problem = Just error } }, Cmd.none )

        _ ->
            ( model, Cmd.none )


updateForm : Model -> Work -> Form.Msg -> ( Model, Cmd Msg )
updateForm model work subMsg =
    let
        ( form, cmd ) =
            Form.update subMsg work.form
    in
    keepEditing model { work | form = form }
        |> Tuple.mapSecond (\save -> Cmd.batch [ Cmd.map FormMsg cmd, save ])


keepEditing : Model -> Work -> ( Model, Cmd Msg )
keepEditing model work =
    ( { model | status = Editing work }
    , if isUnchanged work then
        removeDraft model

      else
        Storage.save ( draftName model, Form.encodeDraft work.form )
    )


goToLogin : Model -> Cmd Msg
goToLogin model =
    Route.replaceUrl (Session.navKey model.session) (Route.Login (Just (route model)))


toSession : Model -> Session
toSession model =
    model.session


subscriptions : Model -> Sub Msg
subscriptions model =
    Sub.batch
        [ editorPortReceiver PortMsg
        , Storage.loaded GotDraft
        , case model.status of
            Editing work ->
                Sub.map FormMsg (Form.subscriptions work.form)

            _ ->
                Sub.none
        ]
