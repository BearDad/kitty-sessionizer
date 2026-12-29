function ksave
    set session ~/.config/kitty/sessions/(basename (pwd)).kitty-session
    __kitty_sessionizer_env
    kitty @ action save_as_session (string escape --no-quoted $session) # kitty splits this again at spaces
end
