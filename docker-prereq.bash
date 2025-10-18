sudo synogroup --add docker $USER
# log out of SSH and back in (group membership applies on new session)
id $USER     # should now include 'docker'
