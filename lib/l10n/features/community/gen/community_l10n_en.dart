// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'community_l10n.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class CommunityL10nEn extends CommunityL10n {
  CommunityL10nEn([String locale = 'en']) : super(locale);

  @override
  String get tabTitle => 'Community';

  @override
  String get sectionFeed => 'Feed';

  @override
  String get sectionChat => 'Chat';

  @override
  String get sectionGuides => 'Guides';

  @override
  String get newPost => 'New post';

  @override
  String get scopeDogs => 'Dogs';

  @override
  String get scopeCats => 'Cats';

  @override
  String get scopeEverything => 'Everything';

  @override
  String get scopeMenuTooltip => 'Choose the animal';

  @override
  String get tagOtherAnimals => 'Other animals';

  @override
  String get forDogs => 'For dogs';

  @override
  String get forCats => 'For cats';

  @override
  String get forOtherAnimals => 'For other animals';

  @override
  String get noRoomsForDogs => 'No rooms for dogs yet. Choose Everything to see all rooms.';

  @override
  String get noRoomsForCats => 'No rooms for cats yet. Choose Everything to see all rooms.';

  @override
  String get feedLoadFailed => 'Cannot load the feed';

  @override
  String get noPostsTitle => 'No posts yet';

  @override
  String get noPostsMessage => 'Be the first to share a photo or a story about your pet.';

  @override
  String get writeAPost => 'Write a post';

  @override
  String postWithPet(String pet) {
    return 'with $pet';
  }

  @override
  String get memberFallbackName => 'Pet lover';

  @override
  String get timeJustNow => 'just now';

  @override
  String timeMinutesAgo(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes min ago',
      one: '1 min ago',
    );
    return '$_temp0';
  }

  @override
  String timeHoursAgo(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours h ago',
      one: '1 h ago',
    );
    return '$_temp0';
  }

  @override
  String timeDaysAgo(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days ago',
      one: '1 day ago',
    );
    return '$_temp0';
  }

  @override
  String get postOptions => 'Post options';

  @override
  String get report => 'Report';

  @override
  String get like => 'Like';

  @override
  String get unlike => 'Unlike';

  @override
  String get comments => 'Comments';

  @override
  String likeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count likes',
      one: '1 like',
      zero: 'No likes',
    );
    return '$_temp0';
  }

  @override
  String commentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count comments',
      one: '1 comment',
      zero: 'No comments',
    );
    return '$_temp0';
  }

  @override
  String get photoLabel => 'Photo';

  @override
  String get reportThanks => 'Thanks. We have hidden this post and will review it.';

  @override
  String get deletePostTitle => 'Delete this post?';

  @override
  String get deletePostBody => 'Its comments and likes go with it. This cannot be undone.';

  @override
  String get postDeleted => 'Your post was deleted.';

  @override
  String get reportTitle => 'Report this post';

  @override
  String get reportBody => 'Tell us what is wrong. We hide the post for you right away and review it.';

  @override
  String get reportSpam => 'Spam or advertising';

  @override
  String get reportAbusive => 'Unkind or abusive';

  @override
  String get reportInappropriate => 'Inappropriate or upsetting';

  @override
  String get reportOther => 'Something else';

  @override
  String get postButton => 'Post';

  @override
  String get composerAudience => 'Everyone in the community can see this';

  @override
  String get composerHint => 'What is your pet up to?';

  @override
  String get composerAbout => 'About';

  @override
  String get composerPhoto => 'Photo';

  @override
  String get composerPhotoPreview => 'The photo for this post';

  @override
  String get removePhoto => 'Remove photo';

  @override
  String get gallery => 'Gallery';

  @override
  String get camera => 'Camera';

  @override
  String get discardTitle => 'Discard this post?';

  @override
  String get discardBody => 'What you have written will be lost.';

  @override
  String get keepWriting => 'Keep writing';

  @override
  String get discard => 'Discard';

  @override
  String get postTitle => 'Post';

  @override
  String get postGoneTitle => 'This post is no longer available';

  @override
  String get postGoneMessage => 'It may have been deleted.';

  @override
  String get backToFeed => 'Back to the feed';

  @override
  String get commentHint => 'Add a comment';

  @override
  String get sendComment => 'Send comment';

  @override
  String get commentsLoadFailed => 'Cannot load the comments.';

  @override
  String get noComments => 'No comments yet. Be the first.';

  @override
  String messageHint(String room) {
    return 'Message $room';
  }

  @override
  String get sendMessage => 'Send message';

  @override
  String get chatLoadFailed => 'Cannot load this conversation';

  @override
  String get noMessagesTitle => 'No messages yet';

  @override
  String get noMessagesMessage => 'Say hello to get the conversation going.';

  @override
  String get ownMessage => 'You';

  @override
  String get roomsLoadFailed => 'Cannot load the chat rooms';

  @override
  String get noRoomsTitle => 'No chat rooms yet';

  @override
  String get noRoomsMessage => 'Rooms will appear here as soon as they open.';

  @override
  String get roomGeneral => 'General';

  @override
  String get roomGeneralAbout => 'Say hello and share your day';

  @override
  String get roomPuppies => 'Puppies';

  @override
  String get roomPuppiesAbout => 'First weeks, teething and sleep';

  @override
  String get roomTraining => 'Training tips';

  @override
  String get roomTrainingAbout => 'What works, one small step at a time';

  @override
  String get roomSeniors => 'Senior dogs';

  @override
  String get roomSeniorsAbout => 'Comfort and care for older friends';

  @override
  String get roomKittens => 'Kittens';

  @override
  String get roomKittensAbout => 'First weeks, litter habits and play';

  @override
  String get roomCatLitter => 'Litter and cleaning';

  @override
  String get roomCatLitterAbout => 'Litter, smell and how many boxes';

  @override
  String get roomCatBehaviour => 'Cat behaviour and play';

  @override
  String get roomCatBehaviourAbout => 'Scratching, night-time energy, a second cat';

  @override
  String get roomSeniorCats => 'Senior cats';

  @override
  String get roomSeniorCatsAbout => 'Comfort and care for older cats';

  @override
  String get roomHealth => 'Health questions';

  @override
  String get roomHealthAbout => 'Ask other owners. For anything urgent, call your vet';

  @override
  String get guidesLoadFailed => 'Cannot load the guides';

  @override
  String get searchGuides => 'Search guides';

  @override
  String get clearSearch => 'Clear search';

  @override
  String get categoryAll => 'All';

  @override
  String get categoryStart => 'Getting started';

  @override
  String get categoryHome => 'Home and cleaning';

  @override
  String get categoryBehaviour => 'Training and behaviour';

  @override
  String get categoryNutrition => 'Nutrition';

  @override
  String get categoryHealth => 'Health and grooming';

  @override
  String get categorySenior => 'Senior care';

  @override
  String get noGuidesForDogsMatch => 'No guides for dogs match';

  @override
  String get noGuidesForCatsMatch => 'No guides for cats match';

  @override
  String matchesElsewhere(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'There are $count matches among the guides for every animal.',
      one: 'There is 1 match among the guides for every animal.',
    );
    return '$_temp0';
  }

  @override
  String get searchEverything => 'Search everything';

  @override
  String get noGuidesMatchTitle => 'No guides match';

  @override
  String get noGuidesMatchMessage => 'Try a different word or another category.';

  @override
  String readTime(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes min read',
      one: '1 min read',
    );
    return '$_temp0';
  }

  @override
  String guideBy(String author) {
    return 'By $author';
  }

  @override
  String guideUpdated(String date) {
    return 'Updated $date';
  }

  @override
  String get tagEnglishOnly => 'English only';

  @override
  String get tagReviewed => 'Reviewed';

  @override
  String get guideTitle => 'Guide';

  @override
  String get guideNotFoundTitle => 'Guide not found';

  @override
  String get guideNotFoundMessage => 'This guide is not in the library any more.';

  @override
  String get backToGuides => 'Back to the guides';

  @override
  String get aboutThisGuide => 'About this guide';

  @override
  String get writtenBy => 'Written by';

  @override
  String get professionalReview => 'Professional review';

  @override
  String get notReviewedByVet => 'Not reviewed by a veterinarian';

  @override
  String get reviewedBy => 'Reviewed by';

  @override
  String reviewedByName(String name) {
    return 'Reviewed by $name';
  }

  @override
  String reviewedOn(String date) {
    return 'reviewed $date';
  }

  @override
  String get lastUpdated => 'Last updated';

  @override
  String get sources => 'Sources';

  @override
  String get noSources => 'None cited';

  @override
  String get noSourcesDetail => 'General, widely accepted pet-care guidance.';

  @override
  String sourceWithPublisher(String title, String publisher) {
    return '$title, $publisher';
  }

  @override
  String get sourceOpenFailed => 'Cannot open this source right now.';

  @override
  String get guideDisclaimer => 'This guide is general guidance and not a substitute for advice from your veterinarian.';

  @override
  String get adviceNotice => 'Members share personal experience, not professional advice.';

  @override
  String get adviceHide => 'Hide';

  @override
  String get contactProfessional => 'Contact a professional';

  @override
  String get errUnreachable => 'Cannot reach the community right now. Please try again.';

  @override
  String get errChatUnreachable => 'Cannot reach the chat right now. Please try again.';

  @override
  String get errOffline => 'Cannot reach the community right now. Check your connection and try again.';

  @override
  String get errPostGone => 'This post is no longer available.';

  @override
  String get errEmptyPost => 'Write something before posting.';

  @override
  String get errEmptyMessage => 'Write something before sending.';

  @override
  String get errNotYourPost => 'You can only delete your own posts.';

  @override
  String get errSignInAgain => 'Please sign in again.';

  @override
  String get errNotAllowed => 'You are not allowed to do that.';

  @override
  String get errTextInvalid => 'That text is empty or too long.';

  @override
  String get errGone => 'This is no longer available.';

  @override
  String get errNotSetUp => 'The community is not set up on the server yet.';

  @override
  String get errPhotoTooLarge => 'That photo is too large. Please choose a smaller one.';

  @override
  String get errPhotoUnsupported => 'Please choose a JPEG, PNG or WebP photo.';

  @override
  String get errPhotoUpload => 'The photo could not be uploaded. Please try again.';

  @override
  String get errCameraNotAllowed => 'Cannot open the camera. Check that WeGotPets is allowed to use it.';

  @override
  String get errPhotosNotAllowed => 'Cannot open your photos. Check that WeGotPets is allowed to see them.';

  @override
  String get errSlowDown => 'That was quick! Please wait a minute before sending more.';

  @override
  String get errNotModerator => 'Only community moderators can do this.';

  @override
  String roomLastMine(String text) {
    return 'You: $text';
  }

  @override
  String roomLastOther(String name, String text) {
    return '$name: $text';
  }

  @override
  String roomUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unread messages',
      one: '1 unread message',
    );
    return '$_temp0';
  }

  @override
  String get chatReply => 'Reply';

  @override
  String get chatCopy => 'Copy';

  @override
  String get chatCopied => 'Message copied';

  @override
  String get chatDeleteTitle => 'Delete this message?';

  @override
  String get chatDeleteBody => 'It disappears for everyone in the room.';

  @override
  String get chatDeleted => 'Message deleted';

  @override
  String get chatReportTitle => 'Report this message';

  @override
  String get chatReportBody => 'Tell us what is wrong. We hide the message for you right away and review it.';

  @override
  String get chatReportThanks => 'Thanks. We have hidden this message and will review it.';

  @override
  String get deleteCommentTitle => 'Delete this comment?';

  @override
  String get deleteCommentBody => 'It disappears for everyone. This cannot be undone.';

  @override
  String get commentDeleted => 'Your comment was deleted.';

  @override
  String get deleteComment => 'Delete comment';

  @override
  String get commentOptions => 'Comment options';

  @override
  String get commentReportTitle => 'Report this comment';

  @override
  String get commentReportBody => 'Tell us what is wrong. We hide the comment for you right away and review it.';

  @override
  String get commentReportThanks => 'Thanks. We have hidden this comment and will review it.';

  @override
  String replyingTo(String name) {
    return 'Replying to $name';
  }

  @override
  String get cancelReply => 'Cancel reply';

  @override
  String get replyUnavailable => 'The original message is not available';

  @override
  String get messageSending => 'Sending…';

  @override
  String get messageNotSent => 'Not sent. Tap to try again.';

  @override
  String get messageNotSentTitle => 'This message was not sent';

  @override
  String newMessages(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new messages',
      one: '1 new message',
    );
    return '$_temp0';
  }

  @override
  String get jumpToLatest => 'Go to the latest message';

  @override
  String get conversationStart => 'This is the start of the conversation';

  @override
  String get addPhoto => 'Add a photo';

  @override
  String get chatPhotoPreview => 'The photo to send';

  @override
  String get openPhoto => 'Open the photo';

  @override
  String reactWith(String emoji) {
    return 'React with $emoji';
  }

  @override
  String reactionsSummary(String emoji, int count) {
    return '$emoji $count';
  }

  @override
  String get roomInfo => 'About this room';

  @override
  String blockMember(String name) {
    return 'Block $name';
  }

  @override
  String blockTitle(String name) {
    return 'Block $name?';
  }

  @override
  String get blockBody => 'Their posts, comments and messages will no longer appear for you. Nobody is told. You can undo this any time under Community safety.';

  @override
  String get blockConfirm => 'Block';

  @override
  String blockedDone(String name) {
    return 'You blocked $name';
  }

  @override
  String get unblock => 'Unblock';

  @override
  String unblockedDone(String name) {
    return '$name is unblocked';
  }

  @override
  String get rulesTitle => 'Community rules';

  @override
  String get rulesIntro => 'WeGotPets is a friendly place for pet owners. Before you share for the first time:';

  @override
  String get rule1 => 'Be kind. Disagree with ideas, not with people.';

  @override
  String get rule2 => 'No selling animals, no ads and no spam.';

  @override
  String get rule3 => 'Share experience, not diagnoses. For anything urgent, call a vet.';

  @override
  String get rule4 => 'Keep private details private, yours and other people\'s.';

  @override
  String get rule5 => 'Report what breaks the rules. Three reports hide something until a moderator looks at it.';

  @override
  String get rulesAgree => 'Agree and continue';

  @override
  String get safetyTitle => 'Community safety';

  @override
  String get safetyIntro => 'Blocking and reporting are private: nobody is told who did it.';

  @override
  String get blockedTitle => 'Blocked members';

  @override
  String get noBlocked => 'You have not blocked anyone.';

  @override
  String get blockedLoadFailed => 'Cannot load your blocked members';

  @override
  String get reviewReports => 'Review reports';

  @override
  String reviewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count waiting',
      one: '1 waiting',
      zero: 'Nothing waiting',
    );
    return '$_temp0';
  }

  @override
  String get reviewEmptyTitle => 'All clear';

  @override
  String get reviewEmptyMessage => 'No reports are waiting for review.';

  @override
  String get reviewLoadFailed => 'Cannot load the reports';

  @override
  String get kindPost => 'Post';

  @override
  String get kindComment => 'Comment';

  @override
  String get kindMessage => 'Chat message';

  @override
  String get kindMeetup => 'Partner ad';

  @override
  String reportCountLine(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count reports',
      one: '1 report',
    );
    return '$_temp0';
  }

  @override
  String get hiddenTag => 'Hidden';

  @override
  String inRoom(String room) {
    return 'In $room';
  }

  @override
  String get keepItem => 'Keep';

  @override
  String get removeItem => 'Remove';

  @override
  String get removeItemTitle => 'Remove it for everyone?';

  @override
  String get removeItemBody => 'It is deleted and cannot be brought back.';

  @override
  String get keptDone => 'Kept. It shows again for everyone.';

  @override
  String get removedDone => 'Removed';

  @override
  String get kindMoment => 'Moment';

  @override
  String get kindQuestion => 'Question';

  @override
  String get kindTip => 'Tip';

  @override
  String get kindRecommendation => 'Recommendation';

  @override
  String get kindLostFound => 'Lost & found';

  @override
  String get kindsAll => 'All posts';

  @override
  String get composerKind => 'What kind of post?';

  @override
  String get composerHintQuestion => 'What would you like to ask other owners?';

  @override
  String get composerHintTip => 'Share something that worked for you';

  @override
  String get composerHintRecommendation => 'A place, a product or a professional you recommend, and why';

  @override
  String get composerHintLostFound => 'Describe the animal, where and when, and how to reach you';

  @override
  String get searchPosts => 'Search posts';

  @override
  String get searchPostsHint => 'Search posts';

  @override
  String get noPostsMatchTitle => 'No posts found';

  @override
  String get noPostsMatchMessage => 'Try other words, another kind of post, or Everything.';

  @override
  String get loadingMorePosts => 'Loading more posts';

  @override
  String get editPost => 'Edit';

  @override
  String get editPostTitle => 'Edit post';

  @override
  String get saveChanges => 'Save';

  @override
  String get postEdited => 'Edited';

  @override
  String get postSaved => 'Your post was updated';

  @override
  String get sharePost => 'Share';

  @override
  String shareText(String name, String text) {
    return '$name on WeGotPets: $text';
  }

  @override
  String get answeredTag => 'Answered';

  @override
  String get helpfulAnswer => 'Helpful answer';

  @override
  String get markHelpful => 'Mark as the helpful answer';

  @override
  String get unmarkHelpful => 'Not the helpful answer';

  @override
  String get markedHelpful => 'Marked as the helpful answer';

  @override
  String get activityTitle => 'Activity';

  @override
  String get activityTooltip => 'Activity';

  @override
  String get activityNew => 'New activity';

  @override
  String get activityEmptyTitle => 'Nothing new yet';

  @override
  String get activityEmptyMessage => 'Comments, likes and answers to your posts and messages show here.';

  @override
  String get activityLoadFailed => 'Cannot load your activity';

  @override
  String activityComment(String name) {
    return '$name commented on your post';
  }

  @override
  String activityLike(String name) {
    return '$name liked your post';
  }

  @override
  String activityReply(String name) {
    return '$name answered your message';
  }

  @override
  String get memberTitle => 'Member';

  @override
  String memberSince(String date) {
    return 'Member since $date';
  }

  @override
  String memberPostCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count posts',
      one: '1 post',
      zero: 'No posts yet',
    );
    return '$_temp0';
  }

  @override
  String get memberPosts => 'Posts';

  @override
  String get memberLoadFailed => 'Cannot load this member';

  @override
  String get memberGoneTitle => 'Member not found';

  @override
  String get memberGoneMessage => 'The account may have been deleted.';

  @override
  String openProfile(String name) {
    return 'Open $name\'s profile';
  }

  @override
  String get editProfile => 'Edit profile';

  @override
  String get profileBio => 'About me';

  @override
  String get profileBioHint => 'A line other members see, such as your pets or what you love talking about';

  @override
  String get profileCity => 'City';

  @override
  String get profileCityHint => 'Optional';

  @override
  String get profileSaved => 'Your profile was updated';

  @override
  String get profilePublicNote => 'Other members see this. Leave anything you prefer to keep private out.';

  @override
  String get blockedMemberNote => 'You blocked this member.';

  @override
  String get muteRoom => 'Mute this room';

  @override
  String get roomMuted => 'Muted: no unread count for this room';

  @override
  String get mutedTag => 'Muted';

  @override
  String get pushTitle => 'Community';

  @override
  String get pushReplies => 'Answers to my chat messages';

  @override
  String get pushComments => 'Comments on my posts';

  @override
  String get pushLostNearby => 'A pet missing near me';

  @override
  String get pushLostNearbyNote => 'Lost mode alerts in towns where I saved a park, have a partner ad or posted lately.';

  @override
  String get pushLikes => 'Likes on my posts';

  @override
  String get pushLikesNote => 'At most one a post every hour.';

  @override
  String get pushNote => 'Sent to this phone even when WeGotPets is closed. Members you blocked never notify you.';

  @override
  String get pushLoadFailed => 'Cannot load your notification choices';

  @override
  String get errChatFull => 'A chat can have up to 30 people.';

  @override
  String get errNotChatAdmin => 'Only the chat\'s admins can do that.';

  @override
  String get errCannotInvite => 'Someone you chose cannot be invited to a chat.';

  @override
  String get errChatClosed => 'This chat is closed.';

  @override
  String get myChats => 'My chats';

  @override
  String get topicRooms => 'Topic rooms';

  @override
  String get newChat => 'New chat';

  @override
  String get noPrivateChats => 'Start a private chat with someone from the community, or from a member page.';

  @override
  String get privateChatsLoadFailed => 'Cannot load your chats';

  @override
  String get privateChat => 'Private chat';

  @override
  String participantCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count participants',
      one: '1 participant',
    );
    return '$_temp0';
  }

  @override
  String invitationFrom(String name) {
    return '$name invited you';
  }

  @override
  String invitationDirect(String name) {
    return '$name wants to chat with you';
  }

  @override
  String get joinChat => 'Join';

  @override
  String get declineInvitation => 'No thanks';

  @override
  String get invitationDeclined => 'Invitation declined';

  @override
  String get invitationJoinNote => 'Join to see the messages and write.';

  @override
  String get invitationsTitle => 'Invitations';

  @override
  String sysCreated(String name) {
    return '$name created the chat';
  }

  @override
  String get sysCreatedMine => 'You created the chat';

  @override
  String sysAdded(String name, String people) {
    return '$name added $people';
  }

  @override
  String sysAddedMine(String people) {
    return 'You added $people';
  }

  @override
  String sysAddedYou(String name) {
    return '$name added you';
  }

  @override
  String sysAddedYouAnd(String name, String people) {
    return '$name added you and $people';
  }

  @override
  String sysJoined(String name) {
    return '$name joined';
  }

  @override
  String get sysJoinedMine => 'You joined';

  @override
  String sysLeft(String name) {
    return '$name left';
  }

  @override
  String get sysLeftMine => 'You left the chat';

  @override
  String sysRemoved(String name, String people) {
    return '$name removed $people';
  }

  @override
  String sysRemovedMine(String people) {
    return 'You removed $people';
  }

  @override
  String sysAdmin(String name, String people) {
    return '$name made $people admin';
  }

  @override
  String sysAdminMine(String people) {
    return 'You made $people admin';
  }

  @override
  String sysAdminYou(String name) {
    return '$name made you admin';
  }

  @override
  String sysRenamed(String name, String title) {
    return '$name renamed the chat to $title';
  }

  @override
  String sysRenamedMine(String title) {
    return 'You renamed the chat to $title';
  }

  @override
  String get chatDetails => 'Chat details';

  @override
  String get addParticipants => 'Add participants';

  @override
  String get adminTag => 'Admin';

  @override
  String get invitedTag => 'Invited';

  @override
  String get youTag => 'You';

  @override
  String get makeAdmin => 'Make admin';

  @override
  String get removeFromChat => 'Remove from chat';

  @override
  String get cancelInvitation => 'Cancel invitation';

  @override
  String memberOptions(String name) {
    return 'Options for $name';
  }

  @override
  String removeMemberTitle(String name) {
    return 'Remove $name from the chat?';
  }

  @override
  String get removeMemberBody => 'Whoever is removed no longer sees the chat or its messages.';

  @override
  String get memberRemovedDone => 'Removed from the chat';

  @override
  String get muteChat => 'Mute chat';

  @override
  String get chatMutedNote => 'Muted: no notifications and no unread count';

  @override
  String get leaveChat => 'Leave chat';

  @override
  String get leaveChatTitle => 'Leave this chat?';

  @override
  String get leaveChatBody => 'You will no longer see it or its messages.';

  @override
  String get leave => 'Leave';

  @override
  String get renameChat => 'Rename';

  @override
  String get chatRenamed => 'Chat renamed';

  @override
  String get chatNameLabel => 'Chat name';

  @override
  String get chatNameHint => 'For example: Morning walks in the park';

  @override
  String invitationsSent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Invitations sent',
      one: 'Invitation sent',
    );
    return '$_temp0';
  }

  @override
  String get searchPeople => 'Search by name';

  @override
  String selectedCount(int count) {
    return '$count selected';
  }

  @override
  String get recentPeople => 'People you talked with recently';

  @override
  String get communityMembersTitle => 'Community members';

  @override
  String get noPeopleFound => 'No one by that name';

  @override
  String get nextStep => 'Next';

  @override
  String get createChat => 'Create chat';

  @override
  String get groupNameTitle => 'Name the chat';

  @override
  String get groupNameNote => 'Everyone in the chat sees its name.';

  @override
  String removePerson(String name) {
    return 'Remove $name';
  }

  @override
  String participantsLimit(int count) {
    return 'Up to $count people in a chat';
  }

  @override
  String get addToChat => 'Add';

  @override
  String get privateMessage => 'Private message';

  @override
  String chatBlockedNote(String name) {
    return 'You blocked $name. Unblock them to write here again.';
  }

  @override
  String otherLeftNote(String name) {
    return '$name is no longer in this chat.';
  }

  @override
  String get inviteAgain => 'Invite again';

  @override
  String get chatGoneTitle => 'This chat is no longer here';

  @override
  String get chatGoneMessage => 'It may have been deleted, or you left it.';

  @override
  String get inPrivateChat => 'In a private chat';

  @override
  String get pushPrivateMessages => 'Messages in my private chats';

  @override
  String get pushChatInvites => 'Invitations to a chat';

  @override
  String get addToCommunity => 'Add to Community';

  @override
  String get addMoment => 'Share a moment';

  @override
  String get addQuestion => 'Ask a question';

  @override
  String get addRecommendation => 'Recommend a place or product';

  @override
  String get addLostFound => 'Lost or found';

  @override
  String get feedNearMe => 'Near me';

  @override
  String composerNear(String city) {
    return 'Near $city';
  }

  @override
  String get composerEverywhere => 'Everywhere';

  @override
  String get composerOtherCity => 'Another city…';

  @override
  String get composerCityTitle => 'Which city?';

  @override
  String get composerCitySearch => 'Search a city';

  @override
  String get composerPlace => 'Place (optional)';

  @override
  String get composerPlaceHelp => 'Clinic, shop, trainer: the name people search for';

  @override
  String get searchPlaces => 'Places';

  @override
  String placeRecommendations(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count recommendations',
      one: '1 recommendation',
    );
    return '$_temp0';
  }

  @override
  String searchAllPlaces(int count) {
    return 'Show all places ($count)';
  }

  @override
  String get searchPostsHeading => 'Posts';

  @override
  String guideShareText(String title, String summary) {
    return 'A WeGotPets guide: $title. $summary';
  }

  @override
  String unreadTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new messages',
      one: '1 new message',
    );
    return '$_temp0';
  }

  @override
  String get unreadOpen => 'Open chats';

  @override
  String get swapStart => 'Continue on WhatsApp';

  @override
  String swapStartBody(String name) {
    return 'If $name agrees, you both see each other\'s number and can carry on in WhatsApp. Until then nobody sees anything.';
  }

  @override
  String get swapPhoneLabel => 'Your WhatsApp number';

  @override
  String get swapPhoneBad => 'That doesn\'t look like a phone number. Outside Israel, start with the country code (+44…).';

  @override
  String swapSend(String name) {
    return 'Ask $name';
  }

  @override
  String swapSent(String name) {
    return 'Asked. $name sees it in this chat.';
  }

  @override
  String swapWaiting(String name) {
    return 'Waiting for $name to agree to WhatsApp.';
  }

  @override
  String get swapWithdraw => 'Withdraw';

  @override
  String swapAsked(String name) {
    return '$name would like to continue on WhatsApp.';
  }

  @override
  String get swapAskedBody => 'If you agree, you swap numbers. Nothing is shared until you do.';

  @override
  String get swapAgree => 'Share my number';

  @override
  String get swapNotNow => 'Not now';

  @override
  String swapAgreeTitle(String name) {
    return 'Swap numbers with $name?';
  }

  @override
  String swapAgreeBody(String name) {
    return '$name gave their number already and sees yours once you share it.';
  }

  @override
  String get swapAccepted => 'Done. You can carry on in WhatsApp.';

  @override
  String swapOpen(String name) {
    return 'Open WhatsApp with $name';
  }

  @override
  String get swapStop => 'Stop sharing numbers';

  @override
  String get swapStopped => 'Numbers are no longer shared.';

  @override
  String swapDeclined(String name) {
    return '$name said not now.';
  }

  @override
  String swapDeclinedRecently(String name) {
    return '$name said not now. You can ask again in a few weeks.';
  }

  @override
  String get swapRateLimited => 'That\'s enough requests for today. Try again tomorrow.';

  @override
  String get swapFailed => 'That didn\'t work. Try again in a moment.';

  @override
  String get swapOpenFailed => 'Couldn\'t open WhatsApp. Is it on this phone?';
}
